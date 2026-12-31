require 'rails_helper'

RSpec.describe Calendar::ExternalNotices::Scheduler do
  let!(:account) do
    create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil').tap { |record| record.enable_features!('calendar_integration') }
  end
  let!(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let!(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:ana) do
    person = account.calendar_resources.create!(name: 'Ana', kind: 'external', phone_number: '+593991234567',
                                                calendar_connection_calendar: calendar, external_inbox: channel.inbox,
                                                external_notices_enabled: true)
    person.update!(external_last_incoming_at: 1.hour.ago)
    person
  end
  let!(:beto) do
    person = account.calendar_resources.create!(name: 'Beto', kind: 'external', phone_number: '+593991234568',
                                                calendar_connection_calendar: calendar, external_inbox: channel.inbox,
                                                external_notices_enabled: true)
    person.update!(external_last_incoming_at: 1.hour.ago)
    person
  end
  let(:team) { account.calendar_resources.create!(name: 'Equipo', kind: 'team', calendar_connection_calendar: calendar) }
  let(:conversation) { create(:conversation, account: account) }
  let(:provider) { instance_double(Whatsapp::Providers::WhatsappCloudService) }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(provider).to receive(:send_message) { "wamid.#{SecureRandom.hex(6)}" }
    allow(Calendar::ExternalNoticeDeliveryJob).to receive(:perform_later)
  end

  def event_for(person)
    account.calendar_events.create!(calendar_connection: connection, external_calendar_id: 'doctor', google_event_id: 'g-1', summary: 'Consulta',
                                    start_at: Time.iso8601('2030-01-15T10:00:00-05:00'), end_at: Time.iso8601('2030-01-15T10:30:00-05:00'),
                                    calendar_resource: person, conversation: conversation, contact: conversation.contact)
  end

  def deliver_all
    CalendarExternalNotice.where(status: 'pending').find_each { |row| Calendar::ExternalNotices::Delivery.new(row).perform }
  end

  def kinds(person) = person.external_notices.order(:id).pluck(:kind, :status)

  it 'tells the previous external person about the cancellation and the new one about a new appointment' do
    event = event_for(ana)
    deliver_all
    event.update!(calendar_resource: beto)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking sent], %w[cancellation sent]])
    expect(kinds(beto)).to eq([%w[booking sent]])
  end

  it 'sends nothing to the previous person while the first notice is still pending' do
    event = event_for(ana)
    event.update!(calendar_resource: beto)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking skipped]])
    expect(kinds(beto)).to eq([%w[booking sent]])
  end

  it 'cancels for the previous external person when the appointment moves to the team' do
    event = event_for(ana)
    deliver_all
    event.update!(calendar_resource: team)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking sent], %w[cancellation sent]])
  end

  it 'sends a new appointment when it moves from the team to an external person' do
    event = event_for(team)
    event.update!(calendar_resource: ana)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking sent]])
  end

  it 'cancels for the previous person when the appointment loses its person' do
    event = event_for(ana)
    deliver_all
    event.update!(calendar_resource: nil)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking sent], %w[cancellation sent]])
  end

  it 'treats a change of person and time together as new for the new person and cancelled for the old one' do
    event = event_for(ana)
    deliver_all
    event.update!(calendar_resource: beto, start_at: event.start_at + 1.hour, end_at: event.end_at + 1.hour)
    deliver_all
    expect(kinds(ana)).to eq([%w[booking sent], %w[cancellation sent]])
    expect(kinds(beto)).to eq([%w[booking sent]])
  end

  it 'invalidates the buttons of the old notice' do
    event = event_for(ana)
    old = ana.external_notices.first
    event.update!(calendar_resource: beto)
    expect(old.reload.current?).to be(false)
  end
end
