require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::EventService do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 1.hour.from_now) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true, hour_start: 8, hour_end: 12) }
  let(:room_calendar) do
    connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true, hour_start: 8, hour_end: 12)
  end
  let(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let(:room) { account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar) }
  let(:offering) { account.calendar_services.create!(name: 'Visit', duration_minutes: 60) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:engine) { described_class.new(account: account, user: user, connection: connection) }
  let(:record) do
    offering.calendar_service_resources.create!(account: account, calendar_resource: person)
    offering.calendar_service_resources.create!(account: account, calendar_resource: room)
    connection.calendar_events.create!(account: account, external_calendar_id: 'doctor', google_event_id: 'booked', summary: 'Visit',
                                       calendar_service: offering, calendar_resource: person, calendar_place: room,
                                       duration_minutes: 30, buffer_minutes: 10,
                                       start_at: Time.iso8601('2030-01-15T09:00:00-05:00'), end_at: Time.iso8601('2030-01-15T09:30:00-05:00'))
  end

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
  end

  it 'offers moves with the booked duration and checks both resources while excluding its current occurrence' do
    event = record
    busy = { 'id' => 'other', 'start' => { 'dateTime' => '2030-01-15T10:00:00-05:00' }, 'end' => { 'dateTime' => '2030-01-15T11:00:00-05:00' } }
    current = { 'id' => 'booked', 'start' => { 'dateTime' => event.start_at.iso8601 }, 'end' => { 'dateTime' => event.end_at.iso8601 } }
    allow(client).to receive(:list_events).with(calendar_id: 'doctor', time_min: anything, time_max: anything).and_return([current])
    allow(client).to receive(:list_events).with(calendar_id: 'room', time_min: anything, time_max: anything).and_return([busy])
    result = engine.available_slots_for_event(event_id: 'booked', calendar_id: 'doctor',
                                              from: Time.iso8601('2030-01-15T08:00:00-05:00'), to: Time.iso8601('2030-01-15T12:00:00-05:00'))
    expect(result).to include(start: '2030-01-15T09:00:00-05:00', end: '2030-01-15T09:30:00-05:00')
    expect(result.pluck(:start)).not_to include('2030-01-15T09:30:00-05:00', '2030-01-15T10:30:00-05:00')
    expect(result).to all(satisfy { |slot| Time.iso8601(slot[:end]) - Time.iso8601(slot[:start]) == 30.minutes })
  end

  it 'keeps moving an accepted event after its resources and calendars are disabled' do
    record
    person.update!(active: false)
    room.update!(active: false)
    calendar.update!(is_enabled: false)
    room_calendar.update!(is_enabled: false)
    expect(engine.available_slots_for_event(event_id: 'booked', calendar_id: 'doctor',
                                            from: Time.iso8601('2030-01-15T08:00:00-05:00'),
                                            to: Time.iso8601('2030-01-15T12:00:00-05:00'))).not_to be_empty
  end
end
