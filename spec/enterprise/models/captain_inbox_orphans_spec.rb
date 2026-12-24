require 'rails_helper'

RSpec.describe CaptainInbox, :captain_llm_key do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:successor) { create(:captain_assistant, account: account, name: 'Successor') }
  let!(:connection) { create(:captain_inbox, inbox: inbox, captain_assistant: assistant) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant) }

  before { account.enable_features!(:captain_integration, :captain_integration_v2) }

  def run_jobs
    perform_enqueued_jobs(except: [Captain::Conversation::ResponseBuilderJob, SendReplyJob])
  end

  def customer_message(text = 'Hola?')
    create(:message, account: account, conversation: conversation.reload, sender: conversation.contact, message_type: :incoming, content: text)
  end

  it 'passes the open conversations to the team when the assistant is disconnected' do
    conversation
    connection.destroy!
    run_jobs

    expect(conversation.reload).to have_attributes(status: 'open', assignee_id: nil, ai_assignee: nil)
    expect(Conversation.queue_unassigned).to include(conversation)
    expect(conversation.messages.where(private: true).last.content).to eq(
      I18n.t('captain.notes.handoff_assistant_disconnected', locale: account.locale)
    )
    expect(conversation.messages.where(private: false).outgoing).to be_empty
  end

  it 'gives the open conversations to the new assistant, which answers the waiting customer' do
    message = customer_message
    connection.destroy!
    create(:captain_inbox, inbox: inbox, captain_assistant: successor)
    run_jobs

    expect(conversation.reload).to have_attributes(status: 'pending', ai_assignee: successor)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.with(conversation, successor, message.id)
    snapshot = Captain::Conversation::TurnAuthority.queued_snapshot(conversation, successor, message.id)
    expect(Captain::Conversation::TurnAuthority).to be_authorized(conversation, successor, snapshot)
  end

  it 'lets the new assistant answer the next customer message' do
    conversation
    connection.destroy!
    create(:captain_inbox, inbox: inbox, captain_assistant: successor)
    run_jobs
    message = customer_message('Sigo aqui')

    expect(conversation.reload.ai_assignee).to eq(successor)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.with(conversation, successor, message.id)
  end

  it 'moves the conversations when the connection itself changes assistant' do
    conversation
    connection.update!(captain_assistant: successor)
    run_jobs

    expect(conversation.reload).to have_attributes(status: 'pending', ai_assignee: successor)
  end

  it 'passes the conversations to the team when the assistant is deleted' do
    conversation
    assistant.reload.destroy!
    run_jobs

    expect(conversation.reload).to have_attributes(status: 'open', assignee_id: nil, ai_assignee: nil)
    expect(conversation.messages.where(private: true).count).to eq(1)
  end

  it 'goes to the team when the new assistant cannot answer now' do
    conversation
    put_account_on_plan(account, monthly_messages: 100, used: 100)
    connection.destroy!
    create(:captain_inbox, inbox: inbox, captain_assistant: successor)
    run_jobs

    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil)
  end

  it 'leaves alone what a person, a resolution or a snooze already took out of Captain' do
    agent = create(:user, account: account)
    taken = create(:conversation, account: account, inbox: inbox).tap { |row| row.update!(status: :open, assignee: agent) }
    resolved = create(:conversation, account: account, inbox: inbox).tap(&:resolved!)
    snoozed = create(:conversation, account: account, inbox: inbox).tap { |row| row.update!(status: :snoozed, snoozed_until: 1.day.from_now) }
    connection.destroy!
    run_jobs

    expect(taken.reload).to have_attributes(status: 'open', assignee: agent)
    expect(resolved.reload).to be_resolved
    expect(snoozed.reload).to be_snoozed
  end

  it 'keeps rescuing the others when one conversation fails' do
    broken = conversation
    healthy = create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant)
    allow(Captain::Conversation::OrphanRescue).to receive(:new).and_call_original
    allow(Captain::Conversation::OrphanRescue).to receive(:new).with(broken).and_raise(StandardError, 'broken')
    connection.destroy!
    run_jobs

    expect(healthy.reload).to be_open
  end
end
