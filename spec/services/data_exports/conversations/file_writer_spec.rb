require 'rails_helper'
require 'zip'

RSpec.describe DataExports::Conversations::FileWriter do
  let(:account) { build_stubbed(:account) }
  let(:format) { 'csv' }
  let(:history) { true }
  let(:size) { 2 }
  let(:text) { 'Nutrición Muñoz 😀 日本' }
  let(:options) do
    { 'schema_version' => DataExports::Conversations::Options::VERSION, 'columns' => %w[display_id contact_name],
      'export_format' => format, 'include_message_history' => history }
  end
  let(:export) do
    instance_double(DataExport, id: 42, account: account, account_id: account.id, export_options: options, processed_records: size)
  end
  let(:fragments) do
    lambda do |kind, &consume|
      size.times do |index|
        record = kind == :conversations ? [index + 1, "=#{text}"] : { message_id: index + 1, content: text }
        data = "#{JSON.generate(record)}\n".b
        split = data.index('ó'.b) + 1
        consume.call(data.byteslice(0, split))
        consume.call(data.byteslice(split..))
      end
    end
  end

  around do |example|
    original = Encoding.default_internal
    Encoding.default_internal = Encoding::UTF_8
    example.run
  ensure
    Encoding.default_internal = original
  end

  history_options = [true, false]
  record_counts = [2, 3500]
  %w[csv xlsx].each do |output_format|
    history_options.each do |include_history|
      context "with #{output_format} and history=#{include_history}" do
        let(:format) { output_format }
        let(:history) { include_history }

        record_counts.each do |record_count|
          context "with #{record_count} conversations" do
            let(:size) { record_count }

            it 'assembles split binary chunks into a readable file with exact rows, messages and safe cells' do
              progress = 0
              described_class.new(export).write(fragments: fragments, progress: -> { progress += 1 }) do |io, name, type|
                expect(extension: File.extname(name), content_type: type).to eq(
                  extension: history ? '.zip' : ".#{format}",
                  content_type: history ? 'application/zip' : DataExports::TabularWriter::CONTENT_TYPES.fetch(format)
                )
                table = io.read
                if history
                  Zip::File.open_buffer(table) do |zip|
                    table = zip.read("conversations.#{format}")
                    messages = zip.read('messages.jsonl').lines.map { |line| JSON.parse(line) }
                    expect(messages).to eq((1..size).map { |id| { 'message_id' => id, 'content' => text } })
                    expect(JSON.parse(zip.read('manifest.json')).fetch('counts')).to eq('conversations' => size, 'messages' => size)
                  end
                end
                if format == 'csv'
                  rows = CSV.parse(table.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
                  expect(rows.map(&:fields)).to eq((1..size).map { |id| ["\t#{id}", "'=#{text}"] })
                else
                  Zip::File.open_buffer(table) do |zip|
                    sheet = Nokogiri::XML(zip.read('xl/worksheets/sheet1.xml')).remove_namespaces!
                    rows = sheet.xpath('//sheetData/row').drop(1).map { |row| row.xpath('c').map(&:text) }
                    expect(rows).to eq((1..size).map { |id| [id.to_s, "'=#{text}"] })
                    expect(sheet.xpath('//f')).to be_empty
                  end
                end
              end
              expect(progress).to eq(size)
            end
          end
        end
      end
    end
  end

  it 'removes intermediate files after failures and retries without duplicating rows or messages' do
    Dir.mktmpdir('export-retry-spec') do |root|
      with_modified_env TMPDIR: root do
        failing_fragments = lambda do |kind, &consume|
          fragments.call(kind, &consume)
          raise IOError, 'interrupted download' if kind == :messages
        end
        3.times do
          expect do
            described_class.new(export).write(fragments: failing_fragments, progress: -> {}) { raise 'must not publish' }
          end.to raise_error(IOError, 'interrupted download')
          expect(Dir.children(root)).to be_empty
        end
        described_class.new(export).write(fragments: fragments, progress: -> {}) do |io|
          Zip::File.open_buffer(io.read) do |zip|
            expect(zip.read('messages.jsonl').lines.size).to eq(size)
            expect(CSV.parse(zip.read('conversations.csv').force_encoding('UTF-8')).size).to eq(size + 1)
          end
        end
        expect(Dir.children(root)).to be_empty
      end
    end
  end
end
