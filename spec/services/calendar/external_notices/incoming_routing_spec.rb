require 'rails_helper'

RSpec.describe Calendar::ExternalNotices::Incoming do
  let!(:account) do
    create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil').tap { |record| record.enable_features!('calendar_integration') }
  end
  let!(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let!(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:resource) do
    account.calendar_resources.create!(name: 'Ana', kind: 'external', phone_number: '+593991234567', calendar_connection_calendar: calendar,
                                       external_inbox: channel.inbox, external_notices_enabled: true)
  end
  let(:conversation) { create(:conversation, account: account) }
  let(:event) do
    account.calendar_events.create!(calendar_connection: connection, external_calendar_id: 'doctor', google_event_id: 'g-1', summary: 'Consulta',
                                    start_at: Time.iso8601('2030-01-15T10:00:00-05:00'), end_at: Time.iso8601('2030-01-15T10:30:00-05:00'),
                                    calendar_resource: resource, conversation: conversation, contact: conversation.contact)
  end
  let(:notice) do
    event
    resource.external_notices.order(:id).last
  end

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  def message(extra = {})
    { id: "wamid.#{SecureRandom.uuid}", from: '593991234567', timestamp: Time.current.to_i.to_s, type: 'text', text: { body: 'Hola' } }.merge(extra)
  end

  def captured?(payload) = described_class.new(inbox: Inbox.find(channel.inbox.id), message: payload).perform

  it 'leaves free text, media and unknown replies to the normal path' do
    notice
    expect(captured?(message)).to be(false)
    expect(captured?(message(type: 'audio', text: nil, audio: { id: 'a' }))).to be(false)
    expect(captured?(message(type: 'image', text: nil, image: { id: 'i' }))).to be(false)
    unknown = message(type: 'button', text: nil, button: { text: 'Otra cosa' }, context: { id: notice.source_id || 'wamid.none' })
    expect(captured?(unknown)).to be(false)
  end

  it 'leaves every message to the normal path when notices are off, the person is inactive or the feature is off' do
    notice
    resource.update!(external_notices_enabled: false)
    expect(captured?(message(text: { body: 'agenda' }))).to be(false)
    resource.update!(external_notices_enabled: true, active: false)
    expect(captured?(message(text: { body: 'agenda' }))).to be(false)
    resource.update!(active: true)
    account.disable_features!('calendar_integration')
    expect(captured?(message(text: { body: 'agenda' }))).to be(false)
  end

  it 'captures the word agenda only while notices are on' do
    expect(captured?(message(text: { body: 'Agenda' }))).to be(true)
  end

  it 'captures an own button and a recognised action that answers a notice' do
    notice.update!(source_id: 'wamid.OUT')
    button = { id: "calendar-external:#{notice.reply_token}:accept", title: 'Puedo atender' }
    own = message(type: 'interactive', text: nil, interactive: { type: 'button_reply', button_reply: button })
    expect(captured?(own)).to be(true)
    by_label = message(type: 'button', text: nil, button: { text: 'No puedo' }, context: { id: 'wamid.OUT' })
    expect(captured?(by_label)).to be(true)
  end

  it 'consumes an old or unknown own button without opening a chat' do
    stale = message(type: 'interactive', text: nil,
                    interactive: { type: 'button_reply', button_reply: { id: 'calendar-external:unknown-token:accept', title: 'Puedo atender' } })
    expect(captured?(stale)).to be(true)
  end

  it 'keeps the 24 hour window fresh only while notices are on' do
    resource.update!(external_notices_enabled: false)
    captured?(message)
    expect(resource.reload.external_last_incoming_at).to be_nil
    resource.update!(external_notices_enabled: true)
    captured?(message)
    expect(resource.reload.external_last_incoming_at).to be_present
  end

  it 'creates the contact and conversation for a normal message through the full webhook' do
    resource.update!(external_notices_enabled: false)
    payload = message
    params = { object: 'whatsapp_business_account', entry: [{ changes: [{ value: {
      contacts: [{ wa_id: payload[:from], profile: { name: 'Ana' } }], messages: [payload]
    } }] }] }.with_indifferent_access
    expect { Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform }
      .to change(Conversation, :count).by(1).and change(Contact, :count).by(1)
  end
end
