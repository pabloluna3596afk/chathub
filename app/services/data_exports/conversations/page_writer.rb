class DataExports::Conversations::PageWriter
  MESSAGE_LIMIT = 250
  BYTE_LIMIT = 4.megabytes

  attr_reader :cursor, :finished_count, :skipped_count

  def initialize(export, batch, rows, transcript)
    @export = export
    @ids = batch.group_ids
    @cursor = batch.start_cursor || { 'index' => 0 }
    @rows = rows
    @transcript = transcript
    @finished_count = @skipped_count = @scanned_messages = 0
  end

  def write
    offset = @cursor.fetch('index')
    ids = @ids.drop(offset)
    rows = conversation_rows(ids)
    messages = DataExports::Conversations::PageMessages.new(@export.account, ids, @cursor) if @transcript
    ids.each_with_index do |id, index|
      return @cursor if full?
      return @cursor unless write_conversation(rows[id], messages)

      @cursor = { 'index' => offset + index + 1 }
    end
    @cursor = nil
  end

  private

  def conversation_rows(ids)
    columns = @export.export_options.fetch('columns')
    records = DataExports::Conversations::Selection.new(account: @export.account, user: @export.initiated_by, filters: {}).scope.where(id: ids).to_a
    builder = DataExports::Conversations::Rows.new(account: @export.account, columns: columns, user: @export.initiated_by)
    records.zip(builder.for_batch(records)).to_h { |record, values| [record.id, { conversation: record, values: values }] }
  end

  def write_conversation(row, messages)
    unless row
      @cursor.key?('id') ? @finished_count += 1 : @skipped_count += 1
      return true
    end
    @rows.puts(JSON.generate(row.fetch(:values))) unless @cursor.key?('id')
    return false if messages && !write_messages(row.fetch(:conversation), messages)

    @finished_count += 1
    true
  end

  def write_messages(conversation, messages)
    messages.each(conversation.id, @cursor) do |message|
      return false if @cursor.key?('id') && full?

      visible = !message.private? || ::Conversations::PrivateNoteVisibility.allowed?(user: @export.initiated_by, message: message,
                                                                                     conversation: conversation)
      @transcript.puts(JSON.generate(DataExports::Conversations::Transcript.record(message, conversation.display_id))) if visible
      @scanned_messages += 1
      @cursor = { 'index' => @cursor.fetch('index'), 'created_at' => message.created_at.utc.iso8601(6), 'id' => message.id }
    end
    true
  end

  def full?
    @scanned_messages >= MESSAGE_LIMIT || @rows.size + (@transcript&.size || 0) >= BYTE_LIMIT
  end
end
