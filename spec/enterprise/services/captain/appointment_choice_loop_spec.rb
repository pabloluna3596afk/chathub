require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# the customer changes service, goes back to the same person, meets equal names or taps a button from an earlier offer.
RSpec.describe Captain::AppointmentSelection, 'choices that could loop' do
  let!(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:ana) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:luis) { account.calendar_resources.create!(name: 'Luis', kind: 'team', calendar_connection_calendar: calendar) }
  let!(:consulta) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 45, buffer_minutes: 10) }
  let!(:limpieza) { account.calendar_services.create!(name: 'Limpieza', duration_minutes: 30) }
  let!(:assistant) do
    create(:captain_assistant, account: account, config: { 'appointments' => {
             'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => 'doctor',
             'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
           } })
  end
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Camila', email: 'camila@example.com') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:check) { Captain::Tools::CheckAvailabilityTool }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [consulta, limpieza].each do |service|
      [ana, luis].each { |person| service.calendar_service_resources.create!(account: account, calendar_resource: person) }
    end
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    allow(Captain::QuickReplies).to receive(:supported?).and_return(true)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive_messages(free_busy: { 'doctor' => [] }, list_events: [], get_event: { 'attendees' => [] })
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(8), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  def availability(**args)
    check.new(assistant).perform(context, from_date: '2030-01-15', to_date: '2030-01-15', **args)
  end

  it 'moves forward every time: service, then person, then times, never the same question twice' do
    first = availability
    expect(first).to include('¿Qué servicio necesitas?')
    second = availability(calendar_service_id: consulta.id)
    expect(second).to include('¿Con quién quieres tu cita?')
    expect(second).not_to include('¿Qué servicio necesitas?')
    third = availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    expect(third).to include('start=')
    expect(third).not_to include('¿Con quién')
  end

  it 'changing service and coming back to the same person asks again only for the new service person, then moves on' do
    availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    switched = availability(calendar_service_id: limpieza.id)
    expect(switched).to include('¿Con quién quieres tu cita?')
    back = availability(calendar_service_id: limpieza.id, calendar_resource_id: ana.id)
    expect(back).to include('start=')
    expect(back).to include("calendar_service_id=#{limpieza.id}")
    expect(back).to include("calendar_resource_id=#{ana.id}")
  end

  it 'a button of an earlier offer resolves to the service and person it was offered for' do
    availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    earlier = Captain::QuickReplies.take(conversation).first['value']
    availability(calendar_service_id: limpieza.id, calendar_resource_id: luis.id)
    later = Captain::QuickReplies.take(conversation).first['value']

    expect(Captain::QuickReplies.choice(conversation, later)).to include('calendar_service_id' => limpieza.id, 'calendar_resource_id' => luis.id)
    expect(Captain::QuickReplies.choice(conversation, earlier)).to include('calendar_service_id' => consulta.id, 'calendar_resource_id' => ana.id)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
