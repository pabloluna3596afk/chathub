require 'rails_helper'
require 'zip'

RSpec.describe DataExports::ConversationsJob do
  self.use_transactional_tests = false

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:history) { true }
  let(:format) { 'csv' }
  let(:options) do
    DataExports::Conversations::Options.new(account: account,
                                            options: { data_type: 'conversations', columns: %w[display_id status contact_document_number],
                                                       filters: { 'statuses' => ['open'] }, include_message_history: history,
                                                       export_format: format }).validate!.stored_options
  end
  let(:export) { DataExports::Admission.new(account).create!(requester: admin, type: 'conversations', options: options) }
  let(:run_id) { export.active_run_id }

  before { account.enable_features!('customer_data_export') }

  around do |example|
    original = Encoding.default_internal
    Encoding.default_internal = Encoding::UTF_8
    example.run
  ensure
    Encoding.default_internal = original
  end

  after do
    users = account.users.to_a
    perform_enqueued_jobs(only: [ActiveRecord::DestroyAssociationAsyncJob, ActiveStorage::PurgeJob]) do
      account.conversations.destroy_all
      account.contacts.destroy_all
      account.inboxes.destroy_all
      account.destroy!
      users.each(&:destroy!)
    end
  end

  history_options = [true, false]
  %w[csv xlsx].each do |output_format|
    history_options.each do |include_history|
      context "with multilingual #{output_format} and history=#{include_history}" do
        let(:format) { output_format }
        let(:history) { include_history }
        let(:text) { 'Nutrición Muñoz 😀 日本' }

        it 'writes batches, downloads binary fragments and publishes the complete readable export' do
          contact = create(:contact, account: account, document_number: text)
          conversation = create(:conversation, account: account, contact: contact)
          message = create(:message, account: account, conversation: conversation, content: text)
          perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }
          expect(export.reload).to have_attributes(status: 'completed', total_records: 1, processed_records: 1)
          message_ids = conversation.messages.order(:created_at, :id).pluck(:id)
          table = export.export_file.download
          if history
            Zip::File.open_buffer(table) do |zip|
              table = zip.read("conversations.#{format}")
              records = zip.read('messages.jsonl').lines.map { |line| JSON.parse(line) }
              expect(records.pluck('message_id')).to eq(message_ids)
              expect(records.find { |record| record.fetch('message_id') == message.id }.fetch('content')).to eq(text)
              expect(JSON.parse(zip.read('manifest.json')).fetch('counts')).to eq('conversations' => 1, 'messages' => message_ids.size)
            end
          end
          if format == 'csv'
            csv = CSV.parse(table.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
            expect(csv['contact_document_number']).to eq(["\t#{text}"])
          else
            Zip::File.open_buffer(table) do |zip|
              sheet = Nokogiri::XML(zip.read('xl/worksheets/sheet1.xml')).remove_namespaces!
              expect(sheet.xpath('//sheetData/row').size).to eq(2)
              expect(sheet.at_xpath('//sheetData/row[2]/c[3]').text).to eq(text)
            end
          end
        end
      end
    end
  end

  it 'resumes tied timestamps without duplicating a row or message after repeated delivery' do
    conversation = create(:conversation, account: account)
    messages = %i[incoming outgoing activity template].map do |type|
      create(:message, account: account, conversation: conversation, message_type: type, private: type == :outgoing,
                       sender: admin, created_at: conversation.created_at)
    end
    stub_const('DataExports::Conversations::PageWriter::MESSAGE_LIMIT', 2)
    described_class.perform_now(export, run_id)
    first = DataExportBatch.for_run(export, run_id).sole
    2.times { described_class.perform_now(export, run_id, first.id) }
    expect(export.reload.processed_records).to eq(0)
    clear_enqueued_jobs
    perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }

    expect(export.reload).to have_attributes(status: 'completed', total_records: 1, processed_records: 1)
    Zip::File.open_buffer(export.export_file.download) do |zip|
      csv = CSV.parse(zip.read('conversations.csv').force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
      expect(csv['display_id']).to eq(["\t#{conversation.display_id}"])
      transcript = zip.read('messages.jsonl').lines.map { |line| JSON.parse(line) }
      expect(transcript.pluck('message_id')).to eq(messages.map(&:id))
      expect(transcript.second.fetch('private')).to be true
      expect(JSON.parse(zip.read('manifest.json')).fetch('counts')).to eq('conversations' => 1, 'messages' => 4)
    end
    expect { described_class.perform_now(export, run_id) }.not_to change(ActiveStorage::Blob, :count)
  end

  it 'fails without publishing when a committed transcript fragment is missing' do
    create(:conversation, account: account)
    described_class.perform_now(export, run_id)
    batch = DataExportBatch.for_run(export, run_id).sole
    described_class.perform_now(export, run_id, batch.id)
    ActiveStorage::Blob.service.delete("#{batch.reload.storage_prefix}messages.jsonl")
    clear_enqueued_jobs
    perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }

    expect(export.reload).to be_failed
    expect(export.export_file).not_to be_attached
    expect(DataExports::CleanupJob).to have_been_enqueued.with(export.id, run_id)
  end

  it 'retries an interrupted archive without duplicating attachments, rows, messages or temporary files' do
    contact = create(:contact, account: account, document_number: 'Nutrición Muñoz 😀 日本')
    conversation = create(:conversation, account: account, contact: contact)
    create(:message, account: account, conversation: conversation, content: contact.document_number)
    interrupted = false
    allow(ActiveStorage::Blob.service).to receive(:download).and_wrap_original do |original, key, &consume|
      if key.end_with?('/messages.jsonl') && !interrupted
        interrupted = true
        original.call(key) do |chunk|
          consume.call(chunk)
          raise IOError, 'interrupted download'
        end
      else
        original.call(key, &consume)
      end
    end
    Dir.mktmpdir('export-job-retry-spec') do |root|
      with_modified_env TMPDIR: root do
        perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }
        expect(Dir.children(root)).to be_empty
      end
    end
    expect(interrupted).to be(true)
    expect(export.reload).to have_attributes(status: 'completed', processed_records: 1, total_records: 1)
    expect(ActiveStorage::Attachment.where(record: export).count).to eq(1)
    Zip::File.open_buffer(export.export_file.download) do |zip|
      expect(CSV.parse(zip.read('conversations.csv').force_encoding('UTF-8')).size).to eq(2)
      expect(zip.read('messages.jsonl').lines.map { |line| JSON.parse(line).fetch('message_id') })
        .to eq(conversation.messages.order(:created_at, :id).pluck(:id))
    end
  end

  it 'exports 3500 multilingual conversations through selection, staging and final publication' do
    ids = []
    contact = create(:contact, account: account, document_number: 'Nutrición Muñoz 😀 日本')
    conversation = create(:conversation, account: account, contact: contact)
    attributes = conversation.attributes.slice(*Conversation.column_names).except('id', 'display_id', 'uuid', 'identifier')
    Conversation.insert_all!(Array.new(3499) { attributes.dup }) # rubocop:disable Rails/SkipsModelValidations
    ids = account.conversations.order(:id).pluck(:id)
    message = create(:message, account: account, conversation: conversation, content: contact.document_number)
    attributes = message.attributes.slice(*Message.column_names).except('id')
    Message.insert_all!(ids.drop(1).map { |id| attributes.merge('conversation_id' => id) }) # rubocop:disable Rails/SkipsModelValidations
    perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }
    expect(export.reload).to have_attributes(status: 'completed', total_records: 3500, processed_records: 3500)
    message_ids = Message.where(conversation_id: ids).reorder(:id).pluck(:id)
    Zip::File.open_buffer(export.export_file.download) do |zip|
      rows = CSV.parse(zip.read('conversations.csv').force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
      expect([rows.size, rows['display_id'].uniq.size]).to eq([3500, 3500])
      expect(rows['contact_document_number'].uniq).to eq(["\t#{contact.document_number}"])
      records = zip.read('messages.jsonl').lines.map { |line| JSON.parse(line) }
      expect(records.pluck('message_id').sort).to eq(message_ids)
      expect(records.count { |record| record.fetch('content') == contact.document_number }).to eq(3500)
      expect(JSON.parse(zip.read('manifest.json')).fetch('counts')).to eq('conversations' => 3500, 'messages' => message_ids.size)
    end
  ensure
    Message.where(conversation_id: ids).delete_all
    Conversation.where(id: ids).delete_all
  end

  it 'revokes a selected run when the requesting administrator loses export access' do
    create(:conversation, account: account)
    described_class.perform_now(export, run_id)
    account.account_users.find_by!(user: admin).update!(role: :agent)
    perform_enqueued_jobs(only: described_class)
    expect(export.reload).to be_failed
    expect(export.export_file).not_to be_attached
  end

  context 'without history' do
    let(:history) { false }

    it 'keeps group order and removes deleted conversations from the final total' do
      stub_const('DataExports::Conversations::BatchSelection::GROUP_SIZE', 1)
      conversations = Array.new(3) { create(:conversation, account: account) }
      described_class.perform_now(export, run_id)
      conversations.second.destroy!
      clear_enqueued_jobs
      perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }
      expect(export.reload).to have_attributes(status: 'completed', total_records: 2, processed_records: 2)
      csv = CSV.parse(export.export_file.download.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
      expect(csv['display_id']).to eq([conversations.last, conversations.first].map { |item| "\t#{item.display_id}" })
    end

    it 'ignores a replaced run and reevaluates selection on a same-entry retry' do
      conversation = create(:conversation, account: account)
      described_class.perform_now(export, run_id)
      old_run = run_id
      export.update!(status: :failed)
      DataExports::Admission.new(account).retry!(export)
      conversation.update!(status: :resolved)
      described_class.perform_now(export, old_run)
      perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, export.reload.active_run_id) }
      expect(export.reload).to have_attributes(status: 'completed', processed_records: 0, total_records: 0)
      expect(export.export_file.download.lines.size).to eq(1)
    end

    context 'with XLSX output' do
      let(:format) { 'xlsx' }

      it 'preserves document zeros in the actual workbook' do
        contact = create(:contact, account: account, document_number: '001234567890123456')
        create(:conversation, account: account, contact: contact)
        perform_enqueued_jobs(only: described_class) { described_class.perform_later(export, run_id) }
        expect(export.reload).to be_completed
        Zip::File.open_buffer(export.export_file.download) do |zip|
          sheet = Nokogiri::XML(zip.read('xl/worksheets/sheet1.xml')).remove_namespaces!
          expect(sheet.at_xpath('//sheetData/row[2]/c[3]').text).to eq('001234567890123456')
          expect(sheet.xpath('//f')).to be_empty
        end
      end
    end
  end
end
