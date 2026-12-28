require 'rails_helper'

RSpec.describe Calendar::ServiceBooking do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let!(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let!(:user) { create(:user, account: account, role: :administrator) }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:room_calendar) { connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true) }
  let!(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:room) { account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar) }
  let!(:service) { account.calendar_services.create!(name: 'Visit', duration_minutes: 30, buffer_minutes: 10) }
  let!(:other_service) { account.calendar_services.create!(name: 'Other visit', duration_minutes: 30) }
  let(:start_at) { Time.iso8601('2030-01-15T10:00:00-05:00') }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:params) do
    { calendar_service_id: service.id, calendar_resource_id: person.id, calendar_place_id: room.id, start: start_at.iso8601 }
  end

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [service, other_service].each do |offering|
      [person, room].each { |resource| offering.calendar_service_resources.create!(account: account, calendar_resource: resource) }
    end
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(12), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  %w[person place].each do |exclusive|
    it "allows just one simultaneous reservation across services sharing a #{exclusive}" do
      second_params = params.merge(calendar_service_id: other_service.id)
      if exclusive == 'person'
        [service, other_service].each { |offering| offering.calendar_service_resources.where(calendar_resource: room).destroy_all }
      else
        other_calendar = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
        other_person = account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: other_calendar)
        other_service.calendar_service_resources.create!(account: account, calendar_resource: other_person)
        second_params[:calendar_resource_id] = other_person.id
      end
      first_params = exclusive == 'person' ? params.except(:calendar_place_id) : params
      second_params = second_params.except(:calendar_place_id) if exclusive == 'person'
      ready = Queue.new
      start = Queue.new
      attempts = [first_params, second_params].map do |attributes|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            ready << true
            start.pop
            described_class.new(account: account, user: user).create(attributes)
            :booked
          rescue Integrations::GoogleCalendar::EventService::SlotBusy
            :busy
          end
        end
      end
      2.times { ready.pop }
      2.times { start << true }
      expect(attempts.map(&:value).sort).to eq([:booked, :busy])
      expect(account.calendar_events.count).to eq(1)
      expect(client).to have_received(:create_event).once
    end
  end

  it 'rejects a free person when the place is occupied, including its post-service pause' do
    room_calendar.calendar_connection.calendar_events.create!(account: account, external_calendar_id: 'room', google_event_id: 'room-only',
                                                              start_at: start_at - 30.minutes, end_at: start_at, buffer_minutes: 10)
    expect { described_class.new(account: account, user: user).create(params) }
      .to raise_error(Integrations::GoogleCalendar::EventService::SlotBusy) { |error| expect(error.conflict).to eq(reason: 'resource_busy') }
    expect(client).not_to have_received(:create_event)
  end

  it 'rejects a free place when the person is occupied' do
    connection.calendar_events.create!(account: account, external_calendar_id: 'doctor', google_event_id: 'doctor-only',
                                       start_at: start_at, end_at: start_at + 30.minutes)
    expect { described_class.new(account: account, user: user).create(params) }
      .to raise_error(Integrations::GoogleCalendar::EventService::SlotBusy)
    expect(client).not_to have_received(:create_event)
  end

  it 'keeps a room occupied for bookings stored on the persons calendar' do
    described_class.new(account: account, user: user).create(params)
    second_calendar = connection.connection_calendars.create!(account: account, external_id: 'second', is_enabled: true)
    second_person = account.calendar_resources.create!(name: 'Second', kind: 'external', calendar_connection_calendar: second_calendar)
    other_service.calendar_service_resources.create!(account: account, calendar_resource: second_person)
    expect do
      described_class.new(account: account,
                          user: user).create(params.merge(calendar_service_id: other_service.id,
                                                          calendar_resource_id: second_person.id))
    end.to raise_error(Integrations::GoogleCalendar::EventService::SlotBusy)
    expect(client).to have_received(:create_event).once
  end
end
