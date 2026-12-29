require 'zip'

class DataExports::Conversations::FileWriter
  def initialize(export)
    @export = export
    @options = export.export_options
    raise ArgumentError, 'Unsupported export file version.' unless @options.fetch('schema_version') == DataExports::Conversations::Options::VERSION

    @format = @options.fetch('export_format')
  end

  def write(fragments:, progress:)
    extension = @options.fetch('include_message_history') ? 'zip' : @format
    name = ExportFilename.build(account: @export.account, resource: 'conversaciones', extension: extension)
    Dir.mktmpdir('conversation-export') do |dir|
      table = File.join(dir, "conversations.#{@format}")
      File.open(table, 'wb') { |io| write_table(io, fragments, progress) }
      path = extension == 'zip' ? File.join(dir, name) : table
      write_archive(path, table, fragments) if extension == 'zip'
      type = extension == 'zip' ? 'application/zip' : DataExports::TabularWriter::CONTENT_TYPES.fetch(@format)
      File.open(path, 'rb') { |io| yield io, name, type }
    end
  end

  private

  def write_table(io, fragments, progress)
    writer = DataExports::TabularWriter.new(io: io, headers: @options.fetch('columns'), format: @format, sheet_name: 'Conversations',
                                            text_headers: DataExports::Conversations::Rows::TEXT_FORCE_HEADERS)
    Tempfile.create('conversation-row-fragments', binmode: true) do |raw|
      fragments.call(:conversations) { |chunk| raw.write(chunk) }
      raw.rewind
      raw.each_line do |line|
        writer.append([JSON.parse(line)])
        progress.call
      end
    end
    writer.finish
  end

  def write_archive(path, table, fragments)
    Zip::OutputStream.open(path) do |zip|
      zip.put_next_entry("conversations.#{@format}")
      File.open(table, 'rb') { |io| IO.copy_stream(io, zip) }
      zip.put_next_entry('messages.jsonl')
      count = 0
      fragments.call(:messages) do |chunk|
        zip.write(chunk)
        count += chunk.count("\n")
      end
      zip.put_next_entry('manifest.json')
      zip.write(JSON.generate(manifest(count)))
    end
  end

  def manifest(message_count)
    { schema_version: DataExports::Conversations::Options::VERSION, export_id: @export.id, account_id: @export.account_id,
      generated_at: Time.current.utc.iso8601(6), conversation_columns: @options.fetch('columns'),
      files: { conversations: "conversations.#{@format}", messages: 'messages.jsonl' },
      counts: { conversations: @export.processed_records, messages: message_count } }
  end
end
