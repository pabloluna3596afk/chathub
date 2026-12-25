require 'rails_helper'

RSpec.describe Whatsapp::IncomingMessageService do
  let(:channel) { create(:channel_whatsapp, sync_templates: false, validate_provider_config: false) }
  let(:source_id) { "wamid.#{SecureRandom.hex(8)}" }
  let(:params) do
    { 'contacts' => [{ 'profile' => { 'name' => 'Luis' }, 'wa_id' => '2423423243' }],
      'messages' => [{ 'from' => '2423423243', 'id' => source_id, 'text' => { 'body' => 'Hola?' }, 'timestamp' => '1633034394',
                       'type' => 'text' }] }.with_indifferent_access
  end

  after { Whatsapp::MessageDedupLock.new(source_id).release! }

  def service
    described_class.new(inbox: channel.inbox, params: params)
  end

  def saved_messages
    channel.inbox.messages.where(source_id: source_id)
  end

  it 'saves the message on the retry when the first attempt could not save it' do
    failing = service
    allow(failing).to receive(:create_messages).and_raise(ActiveRecord::QueryCanceled, 'canceling statement due to statement timeout')
    expect { failing.perform }.to raise_error(ActiveRecord::QueryCanceled)
    expect(saved_messages).to be_empty

    service.perform

    expect(saved_messages.count).to eq(1)
  end

  it 'still ignores a repeated webhook once the message is saved' do
    2.times { service.perform }

    expect(saved_messages.count).to eq(1)
  end

  it 'does not touch the lock of another delivery that is being processed' do
    Whatsapp::MessageDedupLock.new(source_id).acquire!
    service.perform

    expect(saved_messages).to be_empty
    expect(Whatsapp::MessageDedupLock.new(source_id).acquire!).to be_falsey
  end
end
