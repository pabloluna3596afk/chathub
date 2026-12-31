require 'rails_helper'

RSpec.describe Captain::SilenceWatchdogJob, :captain_llm_key do
  let(:account) { create(:account).tap { |record| record.enable_features!(:captain_integration) } }
  let(:inbox) { create(:inbox, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let!(:connection) { create(:captain_inbox, inbox: inbox, captain_assistant: assistant) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant) }
  let(:started_at) { Time.zone.local(2026, 12, 22, 15, 0, 0) }
  let!(:message) { travel_to(started_at) { customer_message } }

  before do
    account.enable_features!(:captain_integration, :captain_integration_v2)
    clear_enqueued_jobs
  end

  def customer_message(row = conversation)
    create(:message, account: account, conversation: row, sender: row.contact, message_type: :incoming)
  end

  def waiting_conversation(at)
    travel_to(at) do
      create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant).tap { |row| customer_message(row) }
    end
  end

  def reply(**attributes)
    travel_to(started_at + 1.minute) do
      create(:message, account: account, conversation: conversation.reload, message_type: :outgoing, **attributes)
    end
  end

  def run(minutes)
    travel_to(started_at + minutes.minutes) { described_class.perform_now }
  end

  def replies
    enqueued_jobs.select { |job| job['job_class'] == 'Captain::Conversation::ResponseBuilderJob' }
  end

  def public_messages
    conversation.messages.where(private: false, message_type: :outgoing)
  end

  it 'retries once and then passes the conversation to the team with a note' do
    run(6)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.with(conversation, assistant, message.id).once

    run(7)
    expect(conversation.reload).to be_pending

    run(12)
    expect(replies.size).to eq(1)
    expect(conversation.reload).to have_attributes(status: 'open', assignee_id: nil, ai_assignee: nil)
    expect(conversation.messages.where(private: true).pluck(:content)).to eq(
      [I18n.t('captain.notes.handoff_customer_unanswered', assistant: assistant.name, locale: account.locale)]
    )
    expect(public_messages).to be_empty
  end

  it 'does not touch the conversation again once it is with the team' do
    [6, 12].each { |minutes| run(minutes) }

    expect { run(30) }.not_to(change { [conversation.messages.count, replies.size] })
  end

  it 'queues a retry that is allowed to answer' do
    run(6)
    conversation.reload
    snapshot = Captain::Conversation::TurnAuthority.queued_snapshot(conversation, assistant, message.id)

    expect(Captain::Conversation::TurnAuthority).to be_authorized(conversation, assistant, snapshot)
  end

  it 'waits for the first minutes to pass' do
    run(4)

    expect(replies).to be_empty
    expect(conversation.reload).to be_pending
  end

  it 'gives a new message its own retry' do
    run(6)
    travel_to(started_at + 8.minutes) { customer_message(conversation.reload) }
    clear_enqueued_jobs
    run(14)

    expect(replies.size).to eq(1)
    expect(conversation.reload).to be_pending
  end

  it 'does nothing once Captain has answered' do
    reply(sender: assistant)
    run(20)

    expect(replies).to be_empty
    expect(conversation.reload).to be_pending
  end

  it 'does not take an automatic message for an answer' do
    reply(sender: nil, content_attributes: { automation_rule_id: 1 })
    run(20)

    expect(replies.size).to eq(1)
  end

  it 'does not interfere with a reply being written' do
    allow(Captain::Conversation::TurnAuthority).to receive(:running?).and_return(true)
    run(20)

    expect(replies).to be_empty
    expect(conversation.reload).to be_pending
  end

  it 'goes straight to the team when a tool already changed something for that message' do
    Captain::Assistant::TransientErrors.mark_message_side_effect!(message.id)
    run(6)

    expect(replies).to be_empty
    expect(conversation.reload).to be_open
  ensure
    Redis::Alfred.delete(Captain::Assistant::TransientErrors.message_key(message.id))
  end

  it 'goes straight to the team when the plan has no replies left, without writing to the customer' do
    travel_to(started_at) { put_account_on_plan(account, monthly_messages: 100, used: 100) }
    run(6)

    expect(replies).to be_empty
    expect(conversation.reload).to be_open
    expect(public_messages).to be_empty
  end

  it 'goes straight to the team outside the schedule of the assistant' do
    assistant.update!(config: assistant.config.merge('response_window' => 'business_hours'))
    inbox.update!(working_hours_enabled: true)
    inbox.working_hours.find_each { |row| row.update!(closed_all_day: true, open_all_day: false) }
    run(6)

    expect(replies).to be_empty
    expect(conversation.reload).to be_open
  end

  it 'does not write an automatic answer to a message of days ago' do
    run(3.days.in_minutes.to_i)

    expect(replies).to be_empty
    expect(conversation.reload).to be_open
  end

  { snoozed: { snoozed_until: Time.utc(2027, 1, 5) }, resolved: {}, pending: { ai_assignee: nil } }.each do |status, attributes|
    it "leaves alone a conversation that is #{status} and not in the hands of Captain" do
      conversation.reload.update!(status: status, **attributes)
      clear_enqueued_jobs

      expect { run(20) }.not_to(change { conversation.reload.attributes.slice('status', 'assignee_id', 'ai_assignee_type') })
      expect(replies).to be_empty
    end
  end

  it 'leaves alone a conversation of a person and one with a running Flow' do
    conversation.reload.update!(assignee: create(:user, account: account))
    in_flow = waiting_conversation(started_at)
    FlowRun.create!(account: account, conversation: in_flow, flow: Flow.create!(account: account, name: 'Encuesta'))
    clear_enqueued_jobs
    run(20)

    expect([conversation, in_flow].map { |row| row.reload.status }).to all(eq('pending'))
    expect(replies).to be_empty
  end

  it 'rescues a conversation left with an assistant that is no longer in its inbox' do
    connection.delete
    run(6)

    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil)
  end

  it 'keeps going when one conversation fails' do
    other = waiting_conversation(started_at + 1.minute)
    clear_enqueued_jobs
    allow(Captain::Conversation::SilenceWatchdog).to receive(:new).and_call_original
    allow(Captain::Conversation::SilenceWatchdog).to receive(:new).with(conversation).and_raise(StandardError, 'broken')
    run(10)

    expect(replies.size).to eq(1)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.with(other, assistant, other.messages.incoming.last.id)
  end

  it 'takes a limited number of conversations, the longest wait first' do
    waiting_conversation(started_at + 1.minute)
    stub_const('Captain::Conversation::SilenceWatchdog::BATCH_SIZE', 1)

    travel_to(started_at + 10.minutes) { expect(Captain::Conversation::SilenceWatchdog.waiting.to_a).to eq([conversation]) }
  end

  it 'can use the partial index' do
    ActiveRecord::Base.connection.execute('SET LOCAL enable_seqscan = off')
    query = Conversation.where(Captain::Conversation::SilenceWatchdog::ATTENDED_SQL).order(:last_activity_at)

    expect(query.explain.inspect).to include('index_conversations_attended_by_captain')
  end

  it 'is queued every minute by the existing scheduler' do
    Conversations::CaptainFollowupJob.perform_now

    expect(described_class).to have_been_enqueued
  end
end
