require 'rails_helper'

RSpec.describe Calendar::ServiceBooking do
  let(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:room_calendar) { connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true) }
  let!(:person) { account.calendar_resources.create!(name: 'Dr. León', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:room) { account.calendar_resources.create!(name: 'Sala', kind: 'place', calendar_connection_calendar: room_calendar) }
  let!(:service) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 30, buffer_minutes: 10, selection_mode: 'first_available') }
  let(:engine) { described_class.new(account: account, user: user) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:start_at) { Time.iso8601('2030-01-15T10:00:00-05:00') }
  let(:params) do
    { calendar_service_id: service.id, calendar_resource_id: person.id, calendar_place_id: room.id,
      start: start_at.iso8601, idempotency_key: 'one-booking' }
  end

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [person, room].each { |resource| service.calendar_service_resources.create!(account: account, calendar_resource: resource) }
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:get_event).and_return({ 'attendees' => [] })
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(12), 'summary' => attributes[:summary], 'etag' => 'etag',
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  it 'stores one service, person, place and immutable duration, ignoring a client-supplied end' do
    result = engine.create(params.merge(end: (start_at + 4.hours).iso8601))
    event = account.calendar_events.sole
    expect(result[:summary]).to eq('Consulta con Dr. León')
    expect(client).to have_received(:create_event).with(hash_including(description: include('para tu cita: Consulta con Dr. León.')))
    expect(event).to have_attributes(calendar_service_id: service.id, calendar_resource_id: person.id, calendar_place_id: room.id,
                                     duration_minutes: 30, buffer_minutes: 10, end_at: start_at + 30.minutes)
    expect(client).to have_received(:list_events).twice
  end

  it 'uses the resolved person in a default invitation booked by Captain' do
    assistant = create(:captain_assistant, account: account, name: 'Aurora')
    described_class.new(account: account, user: assistant).create(params.except(:calendar_resource_id))

    expect(client).to have_received(:create_event).with(hash_including(description: include("para tu cita: Consulta con #{person.name}.")))
    expect(account.calendar_events.sole.calendar_resource).to eq(person)
  end

  it 'recovers a retry after first-free balancing would choose a different person' do
    other_calendar = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
    other = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: other_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: other)
    first = engine.create(params.except(:calendar_resource_id))
    event = account.calendar_events.sole
    allow(client).to receive(:get_event).and_return(
      'id' => event.google_event_id, 'etag' => event.etag, 'start' => { 'dateTime' => event.start_at.iso8601 },
      'end' => { 'dateTime' => event.end_at.iso8601 }
    )
    second = engine.create(params.except(:calendar_resource_id))
    expect(second[:id]).to eq(first[:id])
    expect(client).to have_received(:create_event).once
  end

  it 'rejects a retry of the same key with a different place' do
    engine.create(params)
    expect { engine.create(params.merge(start: (start_at + 2.hours).iso8601)) }
      .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect(client).to have_received(:create_event).once
  end

  it 'keeps original references, duration and pause when moving after editing and deactivating the service' do
    result = engine.create(params)
    event = account.calendar_events.sole
    service.update!(duration_minutes: 240, buffer_minutes: 0, active: false)
    person.update!(active: false)
    allow(client).to receive(:update_event) do |**attributes|
      { 'id' => result[:id], 'summary' => attributes[:summary], 'etag' => 'next',
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection).update(
      result[:id], { calendar_id: calendar.external_id, start: (start_at + 2.hours).iso8601, end: (start_at + 6.hours).iso8601 }
    )
    expect(client).to have_received(:update_event).with(hash_including(description: include('para tu cita: Consulta con Dr. León.')))
    expect(event.reload).to have_attributes(calendar_service_id: service.id, calendar_resource_id: person.id, calendar_place_id: room.id,
                                            duration_minutes: 30, buffer_minutes: 10, end_at: start_at + 150.minutes)
    allow(client).to receive(:delete_event).and_return({})
    Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection).destroy(
      result[:id], { calendar_id: calendar.external_id, note: 'Cancelled' }
    )
    expect(event.reload).to have_attributes(calendar_service_id: service.id, calendar_resource_id: person.id, calendar_place_id: room.id,
                                            duration_minutes: 30, buffer_minutes: 10, appointment_status: 'cancelled')
  end

  it 'rejects a person from another account before any Google write' do
    foreign_account = create(:account)
    foreign_connection = create(:calendar_connection, account: foreign_account)
    foreign_calendar = foreign_connection.connection_calendars.create!(account: foreign_account, external_id: 'foreign', is_enabled: true)
    foreign_person = foreign_account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: foreign_calendar)
    expect { engine.create(params.merge(calendar_resource_id: foreign_person.id)) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(client).not_to have_received(:create_event)
  end

  it 'rejects a disconnected person without creating a local or remote event' do
    connection.update!(is_active: false)
    expect { engine.create(params) }.to raise_error(Integrations::GoogleCalendar::EventService::CalendarNotEnabled)
    expect(account.calendar_events).to be_empty
    expect(client).not_to have_received(:create_event)
  end

  it 'does not fail over after a provider write fails with an uncertain outcome' do
    other_calendar = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
    other = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: other_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: other)
    allow(client).to receive(:create_event).and_raise(Integrations::GoogleCalendar::Client::Error, 'timeout')
    expect { engine.create(params.except(:calendar_resource_id)) }.to raise_error(Integrations::GoogleCalendar::Client::Error)
    expect(client).to have_received(:create_event).once
  end

  it 'respects minimum notice and booking window on the server' do
    service.update!(min_notice_minutes: 1500, booking_window_days: 2)
    expect { engine.create(params) }.to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect { engine.create(params.merge(start: (start_at + 3.days).iso8601)) }
      .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect(client).not_to have_received(:create_event)
  end

  it 'uses the least loaded person, with the stable id as a tie breaker' do
    other_calendar = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
    other = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: other_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: other)
    engine.create(params)
    engine.create(params.except(:calendar_resource_id).merge(start: (start_at + 2.hours).iso8601, idempotency_key: 'second'))
    expect(account.calendar_events.order(:id).pluck(:calendar_resource_id)).to eq([person.id, other.id])
  end

  it 'rejects a service whose cleanup would extend beyond closing' do
    expect { engine.create(params.merge(start: start_at.change(hour: 19, min: 30).iso8601)) }
      .to raise_error(Integrations::GoogleCalendar::EventService::OutsideHours)
    expect(client).not_to have_received(:create_event)
  end

  it 'does not turn a service with an inactive provider into a room-only booking' do
    person.update!(active: false)
    expect { engine.create(params.except(:calendar_resource_id)) }
      .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect(client).not_to have_received(:create_event)
  end

  it 'allows a service deliberately configured for a place without a provider' do
    service.calendar_service_resources.where(calendar_resource: person).destroy_all
    engine.create(params.except(:calendar_resource_id))
    expect(account.calendar_events.sole).to have_attributes(calendar_resource_id: nil, calendar_place_id: room.id)
    expect(client).to have_received(:create_event).with(hash_including(description: include('para tu cita: Consulta.')))
  end

  it 'automatically chooses the only permitted room when another room is restricted' do
    agent = create(:user, account: account, role: :agent)
    room_calendar.update!(all_team_access: false)
    allowed_calendar = connection.connection_calendars.create!(account: account, external_id: 'allowed-room', is_enabled: true)
    allowed_room = account.calendar_resources.create!(name: 'Allowed room', kind: 'place', calendar_connection_calendar: allowed_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: allowed_room)
    described_class.new(account: account, user: agent).create(params.except(:calendar_place_id))
    expect(account.calendar_events.sole.calendar_place_id).to eq(allowed_room.id)
  end
end
