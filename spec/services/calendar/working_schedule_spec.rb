require 'rails_helper'

RSpec.describe Calendar::WorkingSchedule do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true) }
  let(:schedule) { described_class.new(calendar) }
  let(:zone) { Time.find_zone!('America/Guayaquil') }
  let(:engine) { Integrations::GoogleCalendar::EventService.new(account: account, user: nil, connection: connection) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client, list_events: []) }

  before do
    allow(Integrations::GoogleCalendar::TokenService).to receive(:new).and_return(instance_double(Integrations::GoogleCalendar::TokenService,
                                                                                                  access_token: 'local'))
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
  end

  it 'uses the existing calendar hours and working days when no intervals were configured' do
    calendar.update!(working_days: [2], hour_start: 9, hour_end: 18)
    expect(schedule.intervals(Date.new(2030, 1, 15), zone).map { |span| span.map(&:hour) }).to eq([[9, 18]])
    expect(schedule.intervals(Date.new(2030, 1, 16), zone)).to be_empty
  end

  it 'rejects a span crossing the break and accepts one ending exactly when the break starts' do
    calendar.update!(weekly_intervals: { '2' => [[480, 720], [780, 1080]] })
    expect(engine.within_hours?('main', Time.iso8601('2030-01-15T11:30:00-05:00'), Time.iso8601('2030-01-15T12:30:00-05:00'))).to be(false)
    expect(engine.within_hours?('main', Time.iso8601('2030-01-15T11:30:00-05:00'), Time.iso8601('2030-01-15T12:00:00-05:00'))).to be(true)
  end

  it 'closes a date even when its weekday has intervals' do
    calendar.update!(closed_dates: ['2030-01-15'])
    expect(schedule.intervals(Date.new(2030, 1, 15), zone)).to be_empty
  end

  it 'interprets intervals in the current account timezone, including after a zone change' do
    calendar.update!(weekly_intervals: { '2' => [[540, 600]] })
    account.update!(reporting_timezone: 'Europe/Madrid')
    expect(engine.within_hours?('main', Time.iso8601('2030-01-15T08:00:00Z'), Time.iso8601('2030-01-15T09:00:00Z'))).to be(true)
    expect(engine.within_hours?('main', Time.iso8601('2030-01-15T09:00:00-05:00'), Time.iso8601('2030-01-15T10:00:00-05:00'))).to be(false)
  end

  [5, 240].each do |duration|
    it "offers service slots of #{duration} minutes" do
      slots = engine.available_slots(calendar_id: 'main', from: '2030-01-15T00:00:00-05:00', to: '2030-01-16T00:00:00-05:00', duration: duration)
      expect(slots).not_to be_empty
      expect(Time.iso8601(slots.first[:end]) - Time.iso8601(slots.first[:start])).to eq(duration.minutes)
    end
  end

  it 'requires the post-service pause to fit before the calendar closes' do
    calendar.update!(weekly_intervals: { '2' => [[540, 600]] })
    slots = engine.available_slots(calendar_id: 'main', from: '2030-01-15T09:00:00-05:00', to: '2030-01-15T10:00:00-05:00',
                                   duration: 30, buffer_minutes: 10, step_minutes: 5)
    expect(slots.last[:start]).to eq('2030-01-15T09:20:00-05:00')
    expect(slots.last[:end]).to eq('2030-01-15T09:50:00-05:00')
  end

  it 'rejects overlapping, reversed, non-integer and malformed schedules and closed dates' do
    [{ '2' => [[500, 700], [600, 800]] }, { '2' => [[700, 500]] }, { '2' => [['500', 600]] }, { '7' => [] }].each do |weekly|
      calendar.weekly_intervals = weekly
      expect(calendar).not_to be_valid
    end
    calendar.weekly_intervals = {}
    calendar.closed_dates = ['2030-02-30']
    expect(calendar).not_to be_valid
  end
end
