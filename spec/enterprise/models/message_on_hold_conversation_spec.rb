require 'rails_helper'

RSpec.describe Message do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account) }
  let(:team) { create(:team, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent, team: team, created_at: 1.day.ago) }

  before do
    create(:inbox_member, inbox: inbox, user: agent)
    create(:team_member, team: team, user: agent)
  end

  def write(row = conversation, **attributes)
    create(:message, account: account, conversation: row.reload, sender: row.contact, message_type: :incoming, **attributes)
  end

  def count_opened_events
    opened = 0
    allow(Rails.configuration.dispatcher).to receive(:dispatch).and_wrap_original do |original, name, *args, **options|
      opened += 1 if name == Events::Types::CONVERSATION_OPENED
      original.call(name, *args, **options)
    end
    yield
    opened
  end

  it 'opens the conversation again with its agent and team, announcing it once' do
    conversation.pending!

    expect(count_opened_events { write }).to eq(1)
    expect(conversation.reload).to have_attributes(status: 'open', assignee: agent, team: team)
  end

  it 'opens one that had nobody although a business rule asks for an agent or team' do
    conversation.update!(status: :pending, assignee: nil, team: nil)
    inbox.update!(enable_auto_assignment: false)
    rule = { 'id' => 'r1', 'enabled' => true, 'type' => 'require_assignee_on_status',
             'config' => { 'status' => 'open', 'require_team_or_agent' => true } }
    account.update!(settings: account.settings.merge('business_rules' => [rule]))
    held = Conversation.find(conversation.id)
    write(held)

    expect(held.reload).to have_attributes(status: 'open', assignee_id: nil)
  end

  it 'stays on hold after a private note, a reply of the team or an automatic message' do
    conversation.pending!
    write(message_type: :outgoing, sender: agent, private: true)
    write(message_type: :outgoing, sender: nil, content_attributes: { automation_rule_id: 1 })
    write(message_type: :outgoing, sender: agent)
    write(private: true)

    expect(conversation.reload).to be_pending
  end

  it 'stays on hold after an automatic reply of the customer mailbox' do
    conversation.pending!
    write(content_type: :incoming_email, content_attributes: { email: { auto_reply: true } })

    expect(conversation.reload).to be_pending
  end

  it 'leaves the conversation to a Flow that is waiting for the customer' do
    conversation.pending!
    run = FlowRun.create!(account: account, conversation: conversation, flow: Flow.create!(account: account, name: 'Encuesta'), state: :waiting)
    write
    expect(conversation.reload).to be_pending

    run.update!(state: :completed)
    write
    expect(conversation.reload).to be_open
  end

  it 'leaves the conversations of an external bot alone' do
    create(:agent_bot_inbox, inbox: inbox, agent_bot: create(:agent_bot, account: account))
    owned = create(:conversation, account: account, inbox: inbox.reload)
    write(owned)

    expect(owned.reload).to have_attributes(status: 'pending', ai_assignee_type: 'AgentBot')
  end

  it 'leaves the conversations of Captain alone and opens the one a person put on hold in its inbox', :captain_llm_key do
    account.enable_features!(:captain_integration, :captain_integration_v2)
    assistant = create(:captain_assistant, account: account)
    create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
    owned = create(:conversation, account: account, inbox: inbox.reload)
    write(owned)
    expect(owned.reload).to have_attributes(status: 'pending', ai_assignee: assistant)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.once

    held = create(:conversation, account: account, inbox: inbox, created_at: 1.day.ago).tap { |row| row.update!(status: :pending, ai_assignee: nil, assignee: agent) }
    write(held)
    expect(held.reload).to have_attributes(status: 'open', assignee: agent, ai_assignee: nil)
    expect(Captain::Conversation::ResponseBuilderJob).to have_been_enqueued.once
  end

  it 'leaves alone one created pending, as an external system or bot does' do
    created = create(:conversation, account: account, inbox: inbox, status: :pending)
    write(created)

    expect(created.reload).to be_pending
  end

  describe 'in an inbox with an external bot' do
    it 'does not open a held conversation of an inbox with a webhook bot' do
      bot_inbox = create(:inbox, account: account)
      create(:agent_bot_inbox, inbox: bot_inbox, agent_bot: create(:agent_bot, account: account), status: :active)
      held = create(:conversation, account: account, inbox: bot_inbox, created_at: 1.day.ago)
      held.pending!
      write(held)

      expect(held.reload).to be_pending
    end

    it 'does not open a held conversation of an inbox with Dialogflow' do
      bot_inbox = create(:inbox, account: account)
      create(:integrations_hook, :dialogflow, inbox: bot_inbox, account: account)
      held = create(:conversation, account: account, inbox: bot_inbox, created_at: 1.day.ago)
      held.pending!
      write(held)

      expect(held.reload).to be_pending
    end
  end
end
