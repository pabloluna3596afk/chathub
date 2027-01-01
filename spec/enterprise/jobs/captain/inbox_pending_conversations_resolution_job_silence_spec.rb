require 'rails_helper'

RSpec.describe Captain::InboxPendingConversationsResolutionJob, type: :job do
  let(:account) { create(:account).tap { |record| record.enable_features!(:captain_integration) } }
  let(:inbox) { create(:inbox, account: account) }
  let(:assistant) { create(:captain_assistant, account: account, config: { 'auto_resolve_mode' => 'legacy', 'followup' => { 'max_nudges' => 0 } }) }

  before do
    account.enable_features!('captain_integration_v2', 'captain_tasks')
    create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
  end

  def age(row, minutes)
    row.update_columns(last_activity_at: minutes.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
  end

  def quiet_conversation(speaker, minutes: 120)
    create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant).tap do |row|
      attributes = speaker == :customer ? { message_type: :incoming, sender: row.contact } : { message_type: :outgoing, sender: assistant }
      create(:message, account: account, conversation: row, **attributes)
      age(row, minutes)
    end
  end

  def last_note(row)
    row.messages.where(private: true).last&.content
  end

  it 'never closes by time a conversation whose last message is an unanswered customer message' do
    waiting = quiet_conversation(:customer)
    described_class.perform_now(inbox.reload)

    expect(waiting.reload).to have_attributes(status: 'open', assignee_id: nil, ai_assignee: nil)
    expect(last_note(waiting)).to eq(I18n.t('captain.notes.handoff_customer_unanswered', assistant: assistant.name, locale: account.locale))
    expect(waiting.messages.where(private: false, message_type: :outgoing)).to be_empty
  end

  it 'does not count an automatic message as the answer' do
    waiting = quiet_conversation(:customer)
    create(:message, account: account, conversation: waiting, message_type: :outgoing, sender: nil, content_attributes: { automation_rule_id: 1 })
    age(waiting, 120)
    described_class.perform_now(inbox.reload)

    expect(waiting.reload).to be_open
  end

  it 'still closes by time the conversation Captain answered' do
    answered = quiet_conversation(:captain)
    described_class.perform_now(inbox.reload)

    expect(answered.reload).to be_resolved
  end

  it 'reviews the other conversations when one of them fails' do
    rows = [quiet_conversation(:captain, minutes: 180), quiet_conversation(:captain)]
    job = described_class.new
    failed = false
    allow(job).to receive(:resolve_time_based_conversation).and_wrap_original do |original, *args|
      next original.call(*args) if failed

      failed = true
      raise StandardError, 'broken'
    end

    expect { job.perform(inbox.reload) }.not_to raise_error
    expect(rows.map { |row| row.reload.status }).to contain_exactly('pending', 'resolved')
  end

  context 'when a business rule asks for data to resolve' do
    before { account.update!(settings: account.settings.merge('conversation_required_attributes' => ['reason'])) }

    it 'passes to the team what cannot be closed and closes the rest' do
      blocked = quiet_conversation(:captain, minutes: 180)
      complete = quiet_conversation(:captain)
      complete.update!(custom_attributes: { 'reason' => 'done' })
      age(complete, 120)
      described_class.perform_now(inbox.reload)

      expect(complete.reload).to be_resolved
      expect(blocked.reload).to have_attributes(status: 'open', ai_assignee: nil)
      expect(last_note(blocked)).to eq(I18n.t('captain.notes.handoff_close_blocked', assistant: assistant.name, locale: account.locale))
      expect(blocked.messages.where(private: false, message_type: :outgoing).count).to eq(1)
    end
  end

  context 'when a business rule asks for an agent or team to open' do
    before do
      rule = { 'id' => 'r1', 'enabled' => true, 'type' => 'require_assignee_on_status',
               'config' => { 'status' => 'open', 'require_team_or_agent' => true } }
      account.update!(settings: account.settings.merge('business_rules' => [rule]))
    end

    it 'hands the conversation off to the queue anyway and keeps the rule for people' do
      conversation = Conversation.find(quiet_conversation(:customer).id)
      conversation.bot_handoff!

      expect(conversation.reload).to have_attributes(status: 'open', assignee_id: nil, team_id: nil)
      expect(Conversation.queue_unassigned).to include(conversation)

      conversation.resolved!
      expect { conversation.open! }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end
end
