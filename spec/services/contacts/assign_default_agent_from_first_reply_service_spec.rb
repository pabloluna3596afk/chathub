require 'rails_helper'

RSpec.describe Contacts::AssignDefaultAgentFromFirstReplyService do
  let(:plan) { Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, id: agent.id, account: account, assigned_agent: nil) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: agent) }
  let(:message) do
    build(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                    sender: agent, private: false)
  end

  it 'handles repeated service calls after the first persisted reply callback' do
    message.save!
    expect { described_class.new(message: message).perform }.not_to raise_error
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
  end

  it 'does not overwrite an existing assigned agent' do
    other = create(:user, account: account, role: :agent)
    contact.update!(assigned_agent: other)

    described_class.new(message: message).perform
    expect(contact.reload.assigned_agent_id).to eq(other.id)
  end

  it 'requires both effective availability and the independent auto-set preference' do
    account.update!(settings: { contact_owner_auto_set: false })
    described_class.new(message: message).perform
    expect(contact.reload.assigned_agent_id).to be_nil
    account.update!(settings: { contact_owner_enabled: false })
    described_class.new(message: message).perform
    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'does not use the conversation assignee for a bot or missing sender' do
    [create(:agent_bot), nil].each do |sender|
      message.sender = sender
      described_class.new(message: message).perform
      expect(contact.reload.assigned_agent_id).to be_nil
    end
  end

  it 'rejects private notes, incoming messages and campaigns' do
    message.private = true
    described_class.new(message: message).perform
    message.private = false
    message.message_type = :incoming
    described_class.new(message: message).perform
    message.message_type = :outgoing
    message.additional_attributes = { campaign_id: 1 }
    described_class.new(message: message).perform
    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'rejects a human sender who is no longer in the account' do
    message.sender = create(:user)
    described_class.new(message: message).perform
    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'runs through the real first-reply callback without changing reply metrics' do
    message.save!
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    expect(conversation.reload.first_reply_created_at).to be_present
  end
end
