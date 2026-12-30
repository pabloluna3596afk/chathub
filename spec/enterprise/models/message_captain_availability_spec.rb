require 'rails_helper'

RSpec.describe Message do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:message) { create(:message, conversation: conversation, account: account, inbox: conversation.inbox, sender: assistant) }

  it 'does not infer an explanation from an AI author or handoff metadata' do
    message.update!(content_attributes: { captain_handoff: { reason_category: 'customer_request' } })
    expect(message.reload.captain_decision_available?).to be false
    expect(message.dashboard_event_data[:captain_decision_available]).to be false
  end

  it 'advertises an anchored explanation and excludes deleted messages' do
    create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    expect(message.reload.captain_decision_available?).to be true
    message.update!(content_attributes: { deleted: true })
    expect(message.captain_decision_available?).to be false
  end

  it 'uses one decision query to serialize 50 preloaded messages' do
    messages = create_list(:message, 50, conversation: conversation, account: account, inbox: conversation.inbox)
    create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: messages.first)
    queries = []
    subscriber = lambda do |*args|
      payload = args.last
      queries << payload[:sql] if payload[:sql].include?('"captain_decisions"') && payload[:name] != 'SCHEMA'
    end
    flags = nil
    ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
      described_class.preload_payload(messages)
      flags = messages.map(&:captain_decision_available?)
    end
    expect(queries.length).to eq(1)
    expect(flags.count(true)).to eq(1)
    expect(flags.count(false)).to eq(49)
  end

  it 'refreshes the message through the existing permission-aware Cable listener after late attachment' do
    decision = create(:captain_decision, account: account, conversation: conversation, assistant: assistant)
    allow(ActionCableListener.instance).to receive(:message_updated)
    decision.update!(anchor_message: message)
    expect(ActionCableListener.instance).to have_received(:message_updated).with(
      an_object_having_attributes(data: include(message: an_object_having_attributes(id: message.id)))
    )
  end

  it 'removes availability when the last explanation is deleted' do
    decision = create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    decision.destroy!
    expect(message.reload.captain_decision_available?).to be false
  end

  it 'only includes explanation availability in dashboard payloads' do
    create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)

    expect(message.dashboard_event_data[:captain_decision_available]).to be true
    expect(message.push_event_data).not_to have_key(:captain_decision_available)
    expect(message.widget_push_event_data).not_to have_key(:captain_decision_available)
    expect(message.webhook_push_event_data).not_to have_key(:captain_decision_available)
  end

  it 'broadcasts once when multiple explanations are attached in one transaction' do
    message
    allow(ActionCableListener.instance).to receive(:message_updated)

    Captain::Decision.transaction do
      create_list(:captain_decision, 3, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    end

    expect(ActionCableListener.instance).to have_received(:message_updated).once
  end

  it 'does not broadcast additional explanations or edits while availability stays true' do
    create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    allow(ActionCableListener.instance).to receive(:message_updated)

    extra = create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    extra.update!(reason_text: 'Updated explanation')
    extra.destroy!

    expect(ActionCableListener.instance).not_to have_received(:message_updated)
  end

  it 'broadcasts once when the last explanations are deleted in one transaction' do
    decisions = create_list(:captain_decision, 3, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    allow(ActionCableListener.instance).to receive(:message_updated)

    Captain::Decision.transaction { decisions.each(&:destroy!) }

    expect(ActionCableListener.instance).to have_received(:message_updated).once
  end

  it 'refreshes both messages when their only explanation moves' do
    other = create(:message, conversation: conversation, account: account, inbox: conversation.inbox)
    decision = create(:captain_decision, account: account, conversation: conversation, assistant: assistant, anchor_message: message)
    allow(ActionCableListener.instance).to receive(:message_updated)

    decision.update!(anchor_message: other)

    expect(ActionCableListener.instance).to have_received(:message_updated).with(
      an_object_having_attributes(data: include(message: an_object_having_attributes(id: message.id)))
    ).once
    expect(ActionCableListener.instance).to have_received(:message_updated).with(
      an_object_having_attributes(data: include(message: an_object_having_attributes(id: other.id)))
    ).once
  end
end
