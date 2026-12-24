require 'rails_helper'

RSpec.describe Message do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant) }

  before do
    account.enable_features!(:captain_integration, :captain_integration_v2)
    create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'precio')
  end

  def outgoing(**attributes)
    conversation.reload.messages.create!(account_id: account.id, inbox_id: inbox.id, message_type: :outgoing, content: 'Catalogo', **attributes)
  end

  def macro_saying(text)
    create(:macro, account: account, created_by: agent, updated_by: agent, actions: [{ action_name: 'send_message', action_params: [text] }])
  end

  it 'keeps Captain in charge when an automation rule sends a message' do
    rule = create(:automation_rule, account: account, actions: [{ action_name: 'send_message', action_params: ['Catalogo'] }])
    turn = Captain::Conversation::TurnAuthority.capture(conversation.reload, assistant, nil)

    AutomationRules::ActionService.new(rule, account, conversation).perform

    expect(conversation.messages.outgoing.last.content).to eq('Catalogo')
    expect(conversation.reload).to have_attributes(status: 'pending', ai_assignee: assistant)
    expect(Captain::Conversation::TurnAuthority).to be_authorized(conversation, assistant, turn)
  end

  it 'keeps Captain in charge when the system sends a message' do
    outgoing

    expect(conversation.reload).to have_attributes(status: 'pending', ai_assignee: assistant)
  end

  it 'gives the conversation to the agent who writes' do
    outgoing(sender: agent)

    expect(conversation.reload).to have_attributes(status: 'open', assignee: agent, ai_assignee: nil)
  end

  it 'gives the conversation to the agent who runs a macro' do
    Macros::ExecutionService.new(macro_saying('Hola, soy Ana'), conversation.reload, agent).perform

    expect(conversation.messages.outgoing.last.content).to eq('Hola, soy Ana')
    expect(conversation.reload).to have_attributes(status: 'open', assignee: agent, ai_assignee: nil)
  end

  it 'opens the conversation when someone answers from the WhatsApp app' do
    outgoing(content_attributes: { external_echo: true })

    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil)
  end

  it 'opens the conversation when someone answers from Slack without an account here' do
    outgoing(external_source_id_slack: '1700000000.1')

    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil)
  end

  it 'lets a running Flow take the conversation, so both do not answer' do
    FlowRun.create!(account: account, conversation: conversation, flow: Flow.create!(account: account, name: 'Encuesta'))
    outgoing

    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil)
  end
end
