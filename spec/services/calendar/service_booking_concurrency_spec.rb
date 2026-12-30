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
    allow(client).to receive(:get_event).and_return({ 'attendees' => [] })
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(12), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  it 'F-CIT-02 keeps the shared place occupied if the Redis lease expires during the Google POST' do
    second_calendar = connection.connection_calendars.create!(account: account, external_id: 'second', is_enabled: true)
    second_person = account.calendar_resources.create!(name: 'Second', kind: 'external', calendar_connection_calendar: second_calendar)
    other_service.calendar_service_resources.create!(account: account, calendar_resource: second_person)
    nested = false
    second_result = nil
    allow(client).to receive(:create_event) do |**attributes|
      unless nested
        nested = true
        expect(ActiveRecord::Base.connection.transaction_open?).to be(false)
        expect(account.calendar_events.count).to eq(0)
        key = format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'room')
        Redis::Alfred.with { |redis| redis.del(key) }
        begin
          described_class.new(account: account, user: user).create(params.merge(calendar_service_id: other_service.id,
                                                                                calendar_resource_id: second_person.id))
          second_result = :booked
        rescue Integrations::GoogleCalendar::EventService::SlotBusy
          second_result = :busy
        end
      end
      { 'id' => attributes[:event_id] || SecureRandom.hex(12), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    begin
      described_class.new(account: account, user: user).create(params)
    rescue Integrations::GoogleCalendar::EventService::SlotBusy, Integrations::GoogleCalendar::BookingLock::Lost
      nil
    end
    expect(second_result).to eq(:busy)
    expect(account.calendar_events.count).to eq(1)
    expect(client).to have_received(:create_event).once
  end

  it 'keeps a timed out provisional hidden and occupied until Google confirms the preassigned event ID' do
    remote = nil
    allow(client).to receive(:create_event) do |**attributes|
      remote = { 'id' => attributes.fetch(:event_id), 'summary' => attributes[:summary],
                 'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
      raise Net::ReadTimeout
    end
    expect { described_class.new(account: account, user: user).create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    expect([account.calendar_events.count, CalendarEventActivity.count]).to eq([0, 0])
    expect { described_class.new(account: account, user: user).create(params) }
      .to raise_error(Integrations::GoogleCalendar::EventService::SlotBusy)
    engine = Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection)
    %w[doctor room].each do |calendar_id|
      expect(engine.available_slots(calendar_id: calendar_id, from: start_at, to: start_at + 30.minutes, google_busy: [])).to be_empty
    end
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).with(calendar_id: 'doctor', event_id: hold.google_event_id) do
      expect(ActiveRecord::Base.connection.transaction_open?).to be(false)
      remote
    end
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect([CalendarBookingHold.count, account.calendar_events.pluck(:calendar_resource_id, :calendar_place_id, :duration_minutes)])
      .to eq([0, [[person.id, room.id, 30]]])
    expect(client).to have_received(:create_event).once
  end

  it 'does not list an uncertain remote event as an appointment before reconciliation' do
    allow(client).to receive(:create_event).and_raise(Net::ReadTimeout)
    expect { described_class.new(account: account, user: user).create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    remote = { 'id' => hold.google_event_id, 'start' => { 'dateTime' => hold.start_at.iso8601 }, 'end' => { 'dateTime' => hold.end_at.iso8601 } }
    allow(client).to receive(:list_events).and_return([remote])
    engine = Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection)
    expect(engine.list(calendar_id: 'doctor', time_min: start_at.iso8601, time_max: (start_at + 1.hour).iso8601)).to be_empty
  end

  [403, 500].each do |code|
    it "only releases the provisional immediately for a definitive Google rejection, code #{code}" do
      allow(client).to receive(:create_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('failure', code: code))
      expect { described_class.new(account: account, user: user).create(params) }.to raise_error(Integrations::GoogleCalendar::Client::Error)
      expect(CalendarBookingHold.count).to eq(code == 403 ? 0 : 1)
      expect(account.calendar_events.count).to eq(0)
    end
  end

  it 'expires a failed-worker claim only after checking remote absence and retains it while Google is unavailable' do
    allow(client).to receive(:create_event).and_raise(Net::ReadTimeout)
    expect { described_class.new(account: account, user: user).create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    hold.update!(expires_at: 1.second.ago)
    allow(Calendar::ReconcileBookingHoldJob).to receive(:perform_later)
    Calendar::ReconcileEventsJob.new.perform
    expect(Calendar::ReconcileBookingHoldJob).to have_received(:perform_later).with(hold.id)
    allow(client).to receive(:get_event).and_raise(Net::ReadTimeout)
    allow(ChatwootExceptionTracker).to receive(:new).and_return(instance_double(ChatwootExceptionTracker, capture_exception: true))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload.expires_at).to be > Time.current
    expect(account.calendar_events.count).to eq(0)
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('missing', code: 404))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload).to be_abandoned
    expect(CalendarBookingHold.overlapping(account_id: account.id, calendar_ids: %w[doctor room],
                                           first: start_at, last: start_at + 30.minutes)).to be_empty
    expect(account.calendar_events.count).to eq(0)
  end

  it 'protects a move against a legacy room booking after Redis expiry and reports the team limit override' do
    result = described_class.new(account: account, user: user).create(params)
    service.update!(booking_window_days: 1)
    second_result = nil
    moved_start = start_at + 10.days
    allow(client).to receive(:update_event) do |**attributes|
      expect(ActiveRecord::Base.connection.transaction_open?).to be(false)
      key = format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'room')
      Redis::Alfred.with { |redis| redis.del(key) }
      begin
        Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection)
                                                  .create({ calendar_id: 'room', start: moved_start.iso8601 })
        second_result = :booked
      rescue Integrations::GoogleCalendar::EventService::SlotBusy
        second_result = :busy
      end
      { 'id' => result[:id], 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    begin
      Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection)
                                                .update(result[:id], { calendar_id: 'doctor', start: moved_start.iso8601 })
    rescue Integrations::GoogleCalendar::EventService::SlotBusy
      nil
    end
    expect(second_result).to eq(:busy)
    expect(account.calendar_events.count).to eq(1)
    expect(account.calendar_events.sole.start_at).to eq(moved_start)
    allow(client).to receive(:get_event).and_return(
      { 'id' => result[:id], 'summary' => 'Visit',
        'start' => { 'dateTime' => moved_start.iso8601 }, 'end' => { 'dateTime' => (moved_start + 30.minutes).iso8601 } }
    )
    allow(client).to receive(:update_event) do |**attributes|
      { 'id' => result[:id], 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    payload = Integrations::GoogleCalendar::EventService.new(account: account, user: user, connection: connection)
                                                        .update(result[:id], { calendar_id: 'doctor', start: (moved_start + 1.hour).iso8601 })
    expect(payload[:service_limits_overridden]).to be(true)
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
