require 'rails_helper'

RSpec.describe Whatsapp::ReactionService do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let!(:message) { create(:message, :incoming, account: account, inbox: channel.inbox, conversation: conversation, source_id: 'wamid.target') }
  let(:user) { create(:user, account: account) }
  let(:service) { described_class.new(message) }
  let(:payload) { { id: 'wamid.reaction', timestamp: 1.second.from_now.to_i.to_s, reaction: { emoji: '👍' } }.with_indifferent_access }
  let(:url) { "https://graph.facebook.com/v13.0/#{channel.provider_config['phone_number_id']}/messages" }

  it 'stores an incoming reaction without creating a message or changing conversation state or time' do
    previous = conversation.reload.attributes
    expect { service.receive(payload) }.not_to change(Message, :count)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('👍')
    expect(conversation.reload.attributes.except('additional_attributes')).to eq(previous.except('additional_attributes'))
  end

  it 'does not publish a normal message event or run message-created callbacks' do
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    service.receive(payload)
    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(Events::Types::MESSAGE_REACTION_UPDATED, anything, message: message)
    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::MESSAGE_UPDATED, anything, anything)
    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::MESSAGE_CREATED, anything, anything)
  end

  it 'ignores duplicate and older webhooks, including a stale add after removal' do
    service.receive(payload)
    version = message.reload.content_attributes['whatsapp_reaction_version']
    service.receive(payload)
    expect(message.reload.content_attributes['whatsapp_reaction_version']).to eq(version)
    service.receive(payload.merge(id: 'removed', timestamp: payload[:timestamp].to_i + 2, reaction: {}))
    service.receive(payload.merge(id: 'older'))
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('')
  end

  it 'ignores a previously applied add after another reaction and removal in the same second' do
    service.receive(payload)
    service.receive(payload.deep_merge(id: 'changed', reaction: { emoji: '❤️' }))
    service.receive(payload)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('❤️')
    service.receive(payload.merge(id: 'removed', reaction: {}))
    version = message.reload.content_attributes['whatsapp_reaction_version']
    service.receive(payload)
    service.receive(payload.deep_merge(id: 'changed', reaction: { emoji: '❤️' }))
    service.receive(payload.merge(id: 'removed', reaction: {}))
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('')
    expect(message.content_attributes['whatsapp_reaction_version']).to eq(version)
  end

  it 'remembers the previous event when upgrading an existing reaction without an ID history' do
    message.update!(content_attributes: { whatsapp_reactions: { contact: {
                      emoji: '👍', timestamp: payload[:timestamp].to_i, event_id: payload[:id]
                    } } })
    service.receive(payload.deep_merge(id: 'changed', reaction: { emoji: '❤️' }))
    service.receive(payload)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq('❤️')
  end

  it 'bounds applied event IDs per participant while retaining removal IDs' do
    event_ids = Array.new(described_class::MAX_EVENT_IDS) { |index| "old-#{index}" }
    message.update!(content_attributes: { described_class::EVENT_IDS_ATTRIBUTE => { contact: event_ids, business: ['echo'] } })
    service.receive(payload.merge(reaction: {}))
    history = message.reload.content_attributes.fetch(described_class::EVENT_IDS_ATTRIBUTE)
    expect(history['contact']).to eq(event_ids.drop(1) + [payload[:id]])
    expect(history['business']).to eq(['echo'])
  end

  ['🇪🇨', '👍🏽', '👨‍👩‍👧‍👦'].each do |emoji|
    it "preserves the complete #{emoji} grapheme" do
      service.receive(payload.deep_merge(reaction: { emoji: emoji }))
      expect(message.reload.content_attributes.dig('whatsapp_reactions', 'contact', 'emoji')).to eq(emoji)
    end
  end

  it 'shows a reaction on an older message as the list preview, without changing message order' do
    newer = create(:message, :outgoing, account: account, inbox: channel.inbox, conversation: conversation)
    service.receive(payload.merge(timestamp: 5.seconds.from_now.to_i))
    expect(Conversations::WhatsappReactionPreview.load([conversation.reload])[conversation.id]).to include('emoji' => '👍')
    expect(conversation.message_summary.last_message.id).to eq(newer.id)
  end

  it 'hides the list preview after removal or a newer real message' do
    service.receive(payload.merge(timestamp: 1))
    expect(Conversations::WhatsappReactionPreview.load([conversation.reload])).to be_empty
    service.receive(payload.merge(id: 'new', timestamp: 5.seconds.from_now.to_i))
    service.receive(payload.merge(id: 'removed', timestamp: 6.seconds.from_now.to_i, reaction: {}))
    expect(Conversations::WhatsappReactionPreview.load([conversation.reload])).to be_empty
  end

  it 'sends, changes and removes a single business reaction and records the agent' do
    request = stub_request(:post, url).to_return(status: 200, body: { messages: [{ id: 'wamid.sent' }] }.to_json,
                                                 headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('👍', user)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business')).to include('emoji' => '👍', 'user_name' => user.name)
    service.send_reaction('❤️', user)
    service.send_reaction('❤️', user)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business', 'emoji')).to eq('')
    expect(request).to have_been_requested.times(3)
    expect(a_request(:post, url).with { |req| JSON.parse(req.body).dig('reaction', 'emoji') == '' }).to have_been_made.once
  end

  it 'keeps the previous reaction when the provider fails immediately' do
    stub_request(:post, url).to_return(status: 200, body: { messages: [{ id: 'old' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('👍', user)
    stub_request(:post, url).to_return(status: 400, body: '{}', headers: { 'Content-Type' => 'application/json' })
    expect { service.send_reaction('❤️', user) }.to raise_error(CustomExceptions::WhatsappReactionError)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business', 'emoji')).to eq('👍')
  end

  it 'restores the previous reaction after asynchronous failure and ignores failure of an older send' do
    stub_request(:post, url).to_return(status: 200, body: { messages: [{ id: 'first' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('👍', user)
    stub_request(:post, url).to_return(status: 200, body: { messages: [{ id: 'second' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('❤️', user)
    service.process_status(id: 'first', status: 'failed')
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business', 'emoji')).to eq('❤️')
    service.process_status(id: 'second', status: 'failed')
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business')).to include('emoji' => '👍', 'failed' => true)
  end

  it 'does not send after the 24-hour window even when the target is younger than 30 days' do
    message.update!(created_at: 25.hours.ago)
    expect { service.send_reaction('👍', user) }.to raise_error(CustomExceptions::WhatsappReactionError)
    expect(WebMock).not_to have_requested(:post, url)
  end

  it 'keeps provider pricing when the reaction status includes it' do
    stub_request(:post, url).to_return(status: 200, body: { messages: [{ id: 'priced' }] }.to_json,
                                       headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('👍', user)
    service.process_status({ id: 'priced', status: 'sent', timestamp: Time.current.to_i.to_s,
                             pricing: { billable: false, type: 'free_customer_service' } }.with_indifferent_access)
    expect(message.reload.content_attributes.dig('whatsapp_reactions', 'business', 'pricing'))
      .to include('billable' => false, 'type' => 'free_customer_service', 'status' => 'sent')
  end

  it 'rejects a deleted message before the provider call' do
    message.update!(content_attributes: { deleted: true })
    expect { service.send_reaction('👍', user) }.to raise_error(CustomExceptions::WhatsappReactionError)
    expect(WebMock).not_to have_requested(:post, url)
  end

  it 'uses the 360dialog API for that provider' do
    channel.update_columns(provider: 'default') # rubocop:disable Rails/SkipsModelValidations
    request = stub_request(:post, 'https://waba.360dialog.io/v1/messages')
              .with(body: hash_including('type' => 'reaction', 'reaction' => { 'message_id' => message.source_id, 'emoji' => '👍' }))
              .to_return(status: 200, body: { messages: [{ id: '360' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    service.send_reaction('👍', user)
    expect(request).to have_been_requested.once
  end
end
