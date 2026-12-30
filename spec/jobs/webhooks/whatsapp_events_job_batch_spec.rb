require 'rails_helper'

RSpec.describe Webhooks::WhatsappEventsJob do
  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:metadata) { { display_phone_number: channel.phone_number.delete('+'), phone_number_id: channel.provider_config['phone_number_id'] } }
  let(:contact_data) { { wa_id: '593999999999', profile: { name: 'Batch contact' } } }
  let(:first_message) do
    { id: "batch-#{SecureRandom.uuid}", from: contact_data[:wa_id], type: 'text', text: { body: 'First' }, timestamp: Time.current.to_i.to_s }
  end
  let(:second_message) { first_message.deep_merge(id: "batch-#{SecureRandom.uuid}", type: 'text', text: { body: 'Second' }) }
  let(:value) { { metadata: metadata, contacts: [contact_data], messages: [first_message, second_message] } }
  let(:payload) { { object: 'whatsapp_business_account', entry: [{ changes: [{ field: 'messages', value: value }] }] }.with_indifferent_access }

  it 'keeps every incoming message in a Cloud API value' do
    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.where(source_id: [first_message[:id], second_message[:id]]).order(:id).pluck(:content)).to eq(%w[First Second])
  end

  it 'keeps every status in a Cloud API value' do
    messages = Array.new(2) do
      create(:message, account: channel.account, inbox: channel.inbox, message_type: :outgoing, source_id: SecureRandom.uuid)
    end
    value.delete(:messages)
    value[:statuses] = messages.map { |message| { id: message.source_id, status: 'delivered', recipient_id: contact_data[:wa_id] } }

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(messages.map { |message| message.reload.status }).to eq(%w[delivered delivered])
  end

  it 'keeps changes and entries after the first one' do
    payload[:entry].first[:changes].first[:value][:messages] = [first_message]
    other_change = payload[:entry].first[:changes].first.deep_dup
    other_change[:value][:messages] = [second_message]
    payload[:entry] << { changes: [other_change] }

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end

  it 'pairs each message with its own contact before acquiring the sender lock' do
    other_contact = { wa_id: '593988888888', profile: { name: 'Second contact' } }
    value[:contacts] << other_contact
    second_message[:from] = other_contact[:wa_id]

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.find_by!(source_id: first_message[:id]).sender.name).to eq('Batch contact')
    expect(channel.account.messages.find_by!(source_id: second_message[:id]).sender.name).to eq('Second contact')
  end

  it 'processes messages and statuses together without regressing a read status' do
    outgoing = create(:message, account: channel.account, inbox: channel.inbox, message_type: :outgoing, source_id: SecureRandom.uuid)
    value[:statuses] = %w[read delivered].map { |status| { id: outgoing.source_id, status: status } }

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(outgoing.reload.status).to eq('read')
    expect(channel.account.messages.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end

  it 'does not lose a supported message following a reaction' do
    first_message[:type] = 'reaction'

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.find_by(source_id: first_message[:id])).to be_nil
    expect(channel.account.messages.find_by!(source_id: second_message[:id]).content).to eq('Second')
  end

  it 'deduplicates children when Meta redelivers the whole batch' do
    perform_enqueued_jobs(only: described_class) do
      described_class.perform_now(payload)
      described_class.perform_now(payload)
    end

    expect(channel.account.messages.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end

  it 'keeps multiple changes in the same entry' do
    payload[:entry].first[:changes].first[:value][:messages] = [first_message]
    change = payload[:entry].first[:changes].first.deep_dup
    change[:value][:messages] = [second_message]
    payload[:entry].first[:changes] << change

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end

  it 'keeps every coexistence echo without sending it back to WhatsApp' do
    value[:message_echoes] = value.delete(:messages).map { |message| message.merge(from: channel.phone_number, to: contact_data[:wa_id]) }
    payload[:entry].first[:changes].first[:field] = 'smb_message_echoes'

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(payload) }

    expect(channel.account.messages.outgoing.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end

  it 'keeps every incoming message from a legacy 360dialog batch' do
    stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
    legacy = create(:channel_whatsapp, sync_templates: false)
    legacy_payload = value.merge(phone_number: legacy.phone_number).with_indifferent_access

    perform_enqueued_jobs(only: described_class) { described_class.perform_now(legacy_payload) }

    expect(legacy.account.messages.where(source_id: [first_message[:id], second_message[:id]]).count).to eq(2)
  end
end
