require 'rails_helper'

RSpec.describe Calendar::ServiceAvailability do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let!(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'healthy', is_enabled: true) }
  let!(:other_calendar) { connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true) }
  let!(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:other) { account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: other_calendar) }
  let!(:service) { account.calendar_services.create!(name: 'Visit', duration_minutes: 30) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:engine) { described_class.new(account: account, user: nil) }
  let(:query) { { service_id: service.id, from: '2030-01-15T09:00:00-05:00', to: '2030-01-15T12:00:00-05:00' } }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [person, other].each { |resource| service.calendar_service_resources.create!(account: account, calendar_resource: resource) }
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:free_busy).and_return('healthy' => [], 'other' => [], 'room' => [])
  end

  [
    ['meeting', '2030-01-15T10:00:00-05:00', '2030-01-15T11:00:00-05:00'],
    ['partial', '2030-01-15T09:15:00-05:00', '2030-01-15T09:45:00-05:00'],
    ['all day', '2030-01-15T00:00:00-05:00', '2030-01-16T00:00:00-05:00']
  ].each do |label, first, last|
    it "F-CIT-01 excludes anonymous Google #{label} occupancy" do
      allow(client).to receive(:free_busy).and_return('healthy' => [{ 'start' => { 'dateTime' => first }, 'end' => { 'dateTime' => last } }])
      slots = engine.perform(**query, person_id: person.id)[:payload]
      expect(slots.none? { |slot| Time.iso8601(slot[:start]) < Time.iso8601(last) && Time.iso8601(slot[:end]) > Time.iso8601(first) }).to be(true)
      expect(slots).not_to be_empty unless label == 'all day'
    end
  end

  it 'F-CIT-01 excludes a required places Google occupancy without local events' do
    room_calendar = connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true)
    room = account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: room)
    allow(client).to receive(:free_busy).and_return('healthy' => [], 'room' => [
                                                      { 'start' => { 'dateTime' => '2030-01-15T10:00:00-05:00' },
                                                        'end' => { 'dateTime' => '2030-01-15T11:00:00-05:00' } }
                                                    ])
    slots = engine.perform(**query, person_id: person.id, place_id: room.id)[:payload]
    expect(slots.none? { |slot| Time.iso8601(slot[:start]).hour == 10 }).to be(true)
  end

  it 'reads each calendar once for the whole range rather than once per offered slot' do
    result = engine.perform(**query)
    expect(result[:payload].pluck(:calendar_resource_id).uniq.sort).to eq([person.id, other.id])
    expect(client).to have_received(:free_busy).once
    expect(result[:unavailable_calendar_ids]).to be_empty
  end

  it 'returns healthy slots when another calendar fails remotely' do
    allow(client).to receive(:free_busy).and_return('healthy' => [])
    result = engine.perform(**query)
    expect(result[:payload].pluck(:calendar_resource_id).uniq).to eq([person.id])
    expect(result[:unavailable_calendar_ids]).to eq([other_calendar.id])
  end

  it 'does not query a disconnected calendar and still returns healthy slots' do
    separate = create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now)
    other_calendar.update!(calendar_connection: separate)
    separate.update!(is_active: false)
    result = engine.perform(**query)
    expect(result[:payload].pluck(:calendar_resource_id).uniq).to eq([person.id])
    expect(client).to have_received(:free_busy).once
  end

  it 'rejects an excessive query range before contacting Google' do
    expect { engine.perform(**query, to: '2030-04-15T12:00:00-05:00') }
      .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect(client).not_to have_received(:free_busy)
  end

  it 'keeps another connections slots when a slow provider times out' do
    separate = create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now)
    other_calendar.update!(calendar_connection: separate)
    allow(client).to receive(:free_busy) do |calendar_ids:, **|
      if calendar_ids.include?('other')
        sleep 0.05
        raise Net::ReadTimeout
      end
      { 'healthy' => [] }
    end
    result = engine.perform(**query)
    expect(result[:payload].pluck(:calendar_resource_id).uniq).to eq([person.id])
    expect(result[:unavailable_calendar_ids]).to eq([other_calendar.id])
  end

  it 'intersects the persons hours with the single required place' do
    room_calendar = connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true,
                                                            weekly_intervals: { '2' => [[600, 660]] })
    room = account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: room)
    result = engine.perform(**query)
    expect(result[:payload]).not_to be_empty
    expect(result[:payload].pluck(:start).min).to eq('2030-01-15T10:00:00-05:00')
    expect(result[:payload].pluck(:end).max).to eq('2030-01-15T11:00:00-05:00')
    expect(client).to have_received(:free_busy).once
  end

  it 'does not offer a room alone when all configured providers were deactivated' do
    [person, other].each { |resource| resource.update!(active: false) }
    room_calendar = connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true)
    room = account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: room)
    expect { engine.perform(**query) }.to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    expect(client).not_to have_received(:free_busy)
  end

  it 'includes every active provider and batches more than fifty calendars without a business-size limit' do
    49.times do |index|
      agenda = connection.connection_calendars.create!(account: account, external_id: "extra-#{index}", is_enabled: true)
      resource = account.calendar_resources.create!(name: "Provider #{index}", kind: 'external', calendar_connection_calendar: agenda)
      service.calendar_service_resources.create!(account: account, calendar_resource: resource)
    end
    allow(client).to receive(:free_busy) { |calendar_ids:, **| calendar_ids.index_with { [] } }
    result = engine.perform(**query)
    expect(result[:payload].pluck(:calendar_resource_id).uniq.size).to eq(51)
    expect(client).to have_received(:free_busy).twice
    expect(result[:unavailable_calendar_ids]).to be_empty
  end
end
