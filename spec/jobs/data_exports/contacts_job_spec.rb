require 'rails_helper'
require 'zip'

RSpec.describe DataExports::ContactsJob do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:options) { { column_names: %w[document_number name phone_number labels] } }
  let(:export) { DataExports::Admission.new(account).create!(requester: admin, type: 'contacts', options: options) }

  before { account.enable_features!('customer_data_export') }

  %w[csv xlsx].each do |format|
    it "preserves multilingual text and formula protection in the published #{format}" do
      original = Encoding.default_internal
      Encoding.default_internal = Encoding::UTF_8
      text = '=Nutrición Muñoz 😀 日本'
      options[:export_format] = format
      create(:contact, :with_email, account: account, name: text)
      described_class.perform_now(export, export.active_run_id)
      expect(export.reload).to be_completed
      data = export.export_file.download
      if format == 'csv'
        rows = CSV.parse(data.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
        expect(rows['name']).to eq(["'#{text}"])
      else
        Zip::File.open_buffer(data) do |zip|
          sheet = Nokogiri::XML(zip.read('xl/worksheets/sheet1.xml')).remove_namespaces!
          expect(sheet.at_xpath('//sheetData/row[2]/c[2]').text).to eq("'#{text}")
          expect(sheet.xpath('//f')).to be_empty
        end
      end
    ensure
      Encoding.default_internal = original
    end
  end

  it 'exports only the account’s contacts and publishes a safe CSV without replacing the legacy attachment' do
    contact = create(:contact, account: account, name: '=1+1', document_number: '001234567890123456', phone_number: '+593999123456')
    create(:label, account: account, title: 'vip')
    contact.add_labels('vip')
    create(:contact, :with_email, email: 'another-account@example.com')
    described_class.perform_now(export, export.active_run_id)
    expect(export.reload).to have_attributes(status: 'completed', processed_records: 1, total_records: 1)
    csv = CSV.parse(export.export_file.download.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
    expect(csv.headers).to eq(options[:column_names])
    expect(csv.first.fields).to eq(["\t001234567890123456", "'=1+1", "'+593999123456", 'vip'])
    expect(account.reload.contacts_export).not_to be_attached
    expect { described_class.perform_now(export, export.active_run_id) }.not_to change(ActiveStorage::Blob, :count)
  end

  it 'preserves XLSX output and the document’s exact leading zeros' do
    options[:export_format] = 'xlsx'
    create(:contact, account: account, document_number: '001234567890123456', name: '=1+1')
    described_class.perform_now(export, export.active_run_id)
    expect(export.reload).to be_completed
    expect(export.export_file.content_type).to eq('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
    xml = nil
    Zip::File.open_buffer(export.export_file.download) { |archive| xml = archive.read('xl/worksheets/sheet1.xml') }
    sheet = Nokogiri::XML(xml).remove_namespaces!
    expect(sheet.xpath('//f')).to be_empty
    expect(sheet.at_xpath('//sheetData/row[2]/c[1]').text).to eq('001234567890123456')
  end

  it 'does not start a stale run or a run whose requesting user lost export access' do
    expect { described_class.perform_now(export, 'stale') }.not_to(change { export.reload.status })
    account.account_users.find_by!(user: admin).update!(role: :agent)
    described_class.perform_now(export, export.active_run_id)
    expect(export.reload).to be_failed
    expect(export.export_file).not_to be_attached
  end

  it 'finishes an empty selection with a header-only file' do
    described_class.perform_now(export, export.active_run_id)
    expect(export.reload).to have_attributes(status: 'completed', processed_records: 0, total_records: 0)
    expect(export.export_file.download.lines.size).to eq(1)
  end
end
