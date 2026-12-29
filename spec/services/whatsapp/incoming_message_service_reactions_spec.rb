require 'rails_helper'

RSpec.describe Whatsapp::IncomingMessageService do
  let(:channel) { create(:channel_whatsapp, validate_provider_config: false, sync_templates: false) }
  let(:inbox) { channel.inbox }
  let(:conversation) { create(:conversation, account: channel.account, inbox: inbox, status: :resolved) }
  let!(:message) { create(:message, :outgoing, account: channel.account, inbox: inbox, conversation: conversation, source_id: 'wamid.original') }
  let(:payload) do
    { messages: [{ type: 'reaction', id: 'wamid.reaction', from: conversation.contact_inbox.source_id,
                   timestamp: Time.current.to_i.to_s, reaction: { message_id: message.source_id, emoji: '👍' } }] }.with_indifferent_access
  end

  it 'keeps a resolved conversation resolved and does not add unread messages' do
    previous_count = conversation.unread_incoming_messages.count
    expect { described_class.new(inbox: inbox, params: payload).perform }.not_to change(Message, :count)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('👍')
    expect(conversation.reload).to be_resolved
    expect(conversation.unread_incoming_messages.count).to eq(previous_count)
  end

  it 'ignores unknown, deleted, other-inbox and other-contact targets without creating any record' do
    payload[:messages][0][:reaction][:message_id] = 'unknown'
    described_class.new(inbox: inbox, params: payload).perform
    payload[:messages][0][:reaction][:message_id] = message.source_id
    payload[:messages][0][:from] = 'other-contact'
    described_class.new(inbox: inbox, params: payload).perform
    expect(message.reload.content_attributes).not_to have_key('whatsapp_reactions')
    other = create(:channel_whatsapp, validate_provider_config: false, sync_templates: false)
    described_class.new(inbox: other.inbox, params: payload).perform
    message.update!(content_attributes: { deleted: true })
    payload[:messages][0][:from] = conversation.contact_inbox.source_id
    described_class.new(inbox: inbox, params: payload).perform
    expect(message.reload.content_attributes).not_to have_key('whatsapp_reactions')
  end

  context 'when the business reacts to a received message' do
    let!(:message) do
      create(:message, :incoming, account: channel.account, inbox: inbox, conversation: conversation, source_id: 'wamid.received')
    end

    it 'routes pricing and failure statuses to the reaction without changing the original message status' do
      stub_request(:post, 'https://waba.360dialog.io/v1/messages')
        .to_return(status: 200, body: { messages: [{ id: 'wamid.business-reaction' }] }.to_json,
                   headers: { 'Content-Type' => 'application/json' })
      Whatsapp::ReactionService.new(message).send_reaction('👍', create(:user, account: channel.account))
      status = { id: 'wamid.business-reaction', status: 'sent', timestamp: Time.current.to_i.to_s,
                 pricing: { billable: false, type: 'free_customer_service' } }
      described_class.new(inbox: inbox, params: { statuses: [status] }.with_indifferent_access).perform
      expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business', 'pricing', 'billable')).to be false

      status = status.except(:pricing).merge(status: 'failed')
      expect { described_class.new(inbox: inbox, params: { statuses: [status] }.with_indifferent_access).perform }.not_to change(Message, :count)
      expect(message.reload).to be_sent
      expect(message.content_attributes.dig('whatsapp_reactions', 'business')).to eq('failed' => true)
    end
  end
end
