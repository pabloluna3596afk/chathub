require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# spoken times, holidays and pauses (the calendar's busy blocks), and the exact hour the customer asks for.
RSpec.describe Captain::AppointmentSelection, 'calendar rules from the customer side', :customer_agreed do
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
    check.new(assistant).perform(context, calendar_service_id: consulta.id, calendar_resource_id: ana.id, **args)
  end

  # What Google reports for a holiday or a pause: a busy span on the calendar, for both the free/busy and the events lookups.
  def block_calendar(from, to)
    span = { 'start' => { 'dateTime' => from }, 'end' => { 'dateTime' => to } }
    allow(client).to receive_messages(free_busy: { 'doctor' => [span] }, list_events: [span.merge('id' => 'block')])
  end

  it '"a las 3" gives the 15:00 time of the account zone, not another zone' do
    result = availability(from_date: '2030-01-15', at_time: '15:00')
    expect(result).to include('2030-01-15T15:00:00-05:00')
  end

  it 'a holiday that blocks the whole day (busy all day in the calendar) offers no time that day' do
    block_calendar('2030-01-15T00:00:00-05:00', '2030-01-16T00:00:00-05:00')
    result = availability(from_date: '2030-01-15', to_date: '2030-01-15')
    expect(result).not_to include('2030-01-15T')
  end

  it 'a lunch pause (busy 12:00-13:00) is never offered nor accepted when asked directly' do
    block_calendar('2030-01-15T12:00:00-05:00', '2030-01-15T13:00:00-05:00')
    offered = availability(from_date: '2030-01-15', to_date: '2030-01-15')
    expect(offered).to include('2030-01-15T')
    expect(offered).not_to match(/2030-01-15T12:/)
    booked = Captain::Tools::BookAppointmentTool.new(assistant).perform(
      context, start: '2030-01-15T12:00:00-05:00', calendar_service_id: consulta.id, calendar_resource_id: ana.id, customer_confirmed: true
    )
    expect(booked).to include(I18n.t('captain.appointments.slot_busy', locale: 'es'))
    expect(account.calendar_events).to be_empty
  end

  it 'a day the calendar does not work (Sunday) has no times' do
    calendar.update!(working_days: [1, 2, 3, 4, 5])
    expect(availability(from_date: '2030-01-20', to_date: '2030-01-20')).not_to include('2030-01-20T')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
