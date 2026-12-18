require 'rails_helper'

RSpec.describe DataExports::Conversations::PageWriter do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account, assignee: nil) }
  let(:export) do
    DataExport.create!(account: account, initiated_by: agent, data_type: 'conversations', name: 'Export',
                       export_options: { 'columns' => %w[display_id status] })
  end

  before { create(:inbox_member, inbox: conversation.inbox, user: agent) }

  it 'advances its bounded cursor over invisible notes and resumes at the next public message' do
    author = create(:user, account: account)
    hidden = Array.new(3) do
      create(:message, account: account, conversation: conversation, private: true, sender: author, created_at: conversation.created_at)
    end
    visible = create(:message, account: account, conversation: conversation, created_at: conversation.created_at)
    foreign = create(:message)
    batch = DataExportBatch.create!(data_export: export, run_id: SecureRandom.uuid, group_position: 0, page_position: 0,
                                    conversation_ids: [conversation.id, foreign.conversation_id])
    stub_const('DataExports::Conversations::PageWriter::MESSAGE_LIMIT', 2)
    rows = StringIO.new
    transcript = StringIO.new
    page = described_class.new(export, batch, rows, transcript)
    page.write
    expect(page.cursor.fetch('id')).to eq(hidden.second.id)
    expect(transcript.string).to be_empty
    expect(rows.string.lines.size).to eq(1)

    continuation = DataExportBatch.create!(data_export: export, run_id: batch.run_id, group_position: 0, page_position: 1,
                                           start_cursor: page.cursor)
    resumed_rows = StringIO.new
    page = described_class.new(export, continuation, resumed_rows, transcript)
    page.write
    expect(resumed_rows.string).to be_empty
    expect(transcript.string.lines.map { |line| JSON.parse(line).fetch('message_id') }).to eq([visible.id])
    expect(page).to have_attributes(cursor: { 'index' => 1 }, finished_count: 1, skipped_count: 0)
    final = DataExportBatch.create!(data_export: export, run_id: batch.run_id, group_position: 0, page_position: 2,
                                    start_cursor: page.cursor)
    page = described_class.new(export, final, resumed_rows, transcript)
    page.write
    expect(page).to have_attributes(cursor: nil, finished_count: 0, skipped_count: 1)
  end

  it 'includes the requesting author’s own note without relying on Current.user' do
    note = create(:message, account: account, conversation: conversation, private: true, sender: agent)
    batch = DataExportBatch.create!(data_export: export, run_id: SecureRandom.uuid, group_position: 0, page_position: 0,
                                    conversation_ids: [conversation.id])
    transcript = StringIO.new
    Current.user = nil
    described_class.new(export, batch, StringIO.new, transcript).write
    expect(JSON.parse(transcript.string).fetch('message_id')).to eq(note.id)
  end
end
