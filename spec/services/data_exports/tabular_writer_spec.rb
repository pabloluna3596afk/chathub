require 'rails_helper'
require 'zip'

RSpec.describe DataExports::TabularWriter do
  let(:headers) { %w[document_number name phone_number membership] }
  let(:rows) { [['001234567890123456', '=1+1', '+593999123456', false]] }
  let(:io) { StringIO.new }

  it 'writes CSV with a UTF-8 BOM and neutralizes formulas while preserving document and phone text' do
    writer = described_class.new(io: io, headers: headers, format: 'csv', sheet_name: 'Contacts',
                                 text_headers: DataExports::Contacts::Rows::TEXT_FORCE_HEADERS)
    writer.append(rows)
    writer.finish
    expect(writer.content_type).to eq('text/csv')
    expect(io.read).to start_with("\uFEFF")
    result = CSV.parse(io.string.delete_prefix("\uFEFF"), headers: true)
    expect(result.headers).to eq(headers)
    expect(result.first.fields).to eq(["\t001234567890123456", "'=1+1", "'+593999123456", 'false'])
  end

  it 'writes XLSX with literal strings, leading zeros and no formula nodes' do
    writer = described_class.new(io: io, headers: headers, format: 'xlsx', sheet_name: 'Contacts',
                                 text_headers: DataExports::Contacts::Rows::TEXT_FORCE_HEADERS)
    writer.append(rows)
    writer.finish
    expect(writer.content_type).to eq('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
    xml = nil
    Zip::File.open_buffer(io.string) { |archive| xml = archive.read('xl/worksheets/sheet1.xml') }
    sheet = Nokogiri::XML(xml).remove_namespaces!
    expect(sheet.xpath('//f')).to be_empty
    cells = sheet.xpath('//sheetData/row[2]/c')
    expect(cells.first(3).map { |cell| cell['t'] }).to eq(%w[inlineStr inlineStr inlineStr])
    expect(cells.first(3).map(&:text)).to eq(['001234567890123456', "'=1+1", "'+593999123456"])
    expect(cells.last['t']).to eq('b')
    expect(cells.last.text).to eq('0')
  end
end
