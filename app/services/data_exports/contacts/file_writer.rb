class DataExports::Contacts::FileWriter
  CONTENT_TYPES = {
    'csv' => 'text/csv',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  }.freeze

  attr_reader :content_type

  def initialize(io:, headers:, format:)
    @io = io
    @format = format
    @content_type = CONTENT_TYPES.fetch(format)
    @text_columns = headers.map { |header| DataExports::Contacts::Rows::TEXT_FORCE_HEADERS.include?(header) }
    if format == 'xlsx'
      @package = Axlsx::Package.new
      @types = @text_columns.map { |text| text ? :string : nil }
      @sheet = Exports::SafeCell.sheet(@package.workbook.add_worksheet(name: 'Contacts'))
      @sheet.add_row(headers)
    else
      @io.write("\uFEFF")
      @csv = CSV.new(@io)
      @csv << headers
    end
  end

  def append(rows)
    rows.each do |row|
      if @format == 'xlsx'
        @sheet.add_row(row.map { |cell| cell.nil? ? '' : cell }, types: @types)
      else
        @csv << row.map.with_index { |cell, index| @text_columns[index] ? Exports::SafeCell.text(cell) : Exports::SafeCell.value(cell) }
      end
    end
  end

  def finish
    IO.copy_stream(@package.to_stream, @io) if @format == 'xlsx'
    @io.flush
    @io.rewind
  end
end
