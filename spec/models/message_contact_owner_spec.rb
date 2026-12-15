require 'rails_helper'

RSpec.describe Message do
  let(:plan) { Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: agent) }

  it 'sets the owner on the first real human reply after a bot without changing the first-reply metric' do
    bot_reply = create(:message, account: account, conversation: conversation, inbox: inbox,
                                 message_type: :outgoing, sender: create(:agent_bot))
    expect(conversation.reload.first_reply_created_at).to eq(bot_reply.reload.created_at)
    expect(contact.reload.assigned_agent_id).to be_nil

    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: agent)

    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    expect(conversation.reload.first_reply_created_at).to eq(bot_reply.created_at)
  end

  it 'sets the owner after a persisted automation reply while preserving automation reply metrics' do
    automated_reply = Messages::MessageBuilder.new(
      nil, conversation, { content: 'Automated reply', content_attributes: { automation_rule_id: 1 } }
    ).perform
    expect(automated_reply.sender).to be_nil
    expect(conversation.reload.first_reply_created_at).to eq(automated_reply.reload.created_at)
    expect(contact.reload.assigned_agent_id).to be_nil

    Messages::MessageBuilder.new(agent, conversation, { content: 'Human reply' }).perform

    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    expect(conversation.reload.first_reply_created_at).to eq(automated_reply.created_at)
  end

  [
    { automation_rule_id: 1 },
    { message_source: { type: 'automation', id: 1, name: 'Automation' } },
    { message_source: { type: 'flow', id: 1, name: 'Flow' } }
  ].each do |attributes|
    it "excludes generated User replies attributed as #{attributes.inspect} from the first human reply" do
      generated = create(:message, account: account, conversation: conversation, inbox: inbox,
                                   message_type: :outgoing, sender: agent, content_attributes: attributes)
      expect(contact.reload.assigned_agent_id).to be_nil
      expect(conversation.reload.first_reply_created_at).to eq(generated.reload.created_at)

      create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: agent)

      expect(contact.reload.assigned_agent_id).to eq(agent.id)
      expect(conversation.reload.first_reply_created_at).to eq(generated.created_at)
    end
  end

  it 'does not set a cleared owner again on a later public human reply' do
    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: agent)
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    contact.update!(assigned_agent: nil)

    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: agent)

    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'does not let private notes or campaigns consume the first public human reply' do
    create(:message, account: account, conversation: conversation, inbox: inbox,
                     message_type: :outgoing, sender: agent, private: true)
    create(:message, account: account, conversation: conversation, inbox: inbox,
                     message_type: :outgoing, sender: agent, additional_attributes: { campaign_id: 1 })
    expect(contact.reload.assigned_agent_id).to be_nil

    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: agent)

    expect(contact.reload.assigned_agent_id).to eq(agent.id)
  end

  it 'allows a human-triggered macro to be the first public human reply' do
    create(:message, account: account, conversation: conversation, inbox: inbox,
                     message_type: :outgoing, sender: agent, content_attributes: { message_source: { type: 'macro', id: 1, name: 'Macro' } })

    expect(contact.reload.assigned_agent_id).to eq(agent.id)
  end
end
