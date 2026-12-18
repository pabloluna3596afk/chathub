require 'rails_helper'

RSpec.describe Captain::InboxPendingConversationsResolutionJob, type: :job do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, :with_email, account: account) }
  let(:followup) { { 'inactivity_enabled' => false } }
  let(:assistant) do
    create(:captain_assistant, account: account, config: { 'auto_resolve_mode' => 'evaluated', 'followup' => followup,
                                                           'send_inactivity_resolution_message' => false })
  end
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant) }

  before do
    account.enable_features!('captain_integration_v2', 'captain_tasks')
    create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
    create(:message, account: account, conversation: conversation, sender: assistant, message_type: :outgoing, created_at: 2.hours.ago)
    travel 3.hours
  end

  it 'closes an unanswered email through the existing closer and reopens when its customer replies' do
    expect(Captain::ConversationCompletionService).not_to receive(:new)
    described_class.perform_now(inbox)
    expect(conversation.reload).to be_resolved
    expect(conversation.messages.where(private: true).last.content).to eq(
      I18n.t('captain.notes.closed_unanswered', assistant: assistant.name, locale: account.locale)
    )
    create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming)
    expect(conversation.reload).not_to be_resolved
  end

  context 'with follow-up reminders enabled' do
    let(:followup) { { 'inactivity_enabled' => true, 'max_nudges' => 1 } }

    it 'leaves an unanswered email pending for the nudger instead of resolving it early' do
      expect(Captain::ConversationCompletionService).not_to receive(:new)
      expect { described_class.perform_now(inbox) }.not_to(change { conversation.messages.count })
      expect(conversation.reload).to be_pending
    end
  end

  it 'keeps a human-owned email outside automatic resolution' do
    human = create(:user, account: account)
    conversation.update!(assignee: human)
    expect(Captain::ConversationCompletionService).not_to receive(:new)
    described_class.perform_now(inbox)
    expect(conversation.reload).to have_attributes(status: 'pending', assignee_id: human.id)
  end
end
