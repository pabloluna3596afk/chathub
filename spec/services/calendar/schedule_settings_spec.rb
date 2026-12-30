require 'rails_helper'

RSpec.describe Calendar::ScheduleSettings do
  let(:account) { create(:account) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) do
    connection.connection_calendars.create!(account: account, external_id: 'general', is_enabled: true,
                                            weekly_intervals: { '1' => [[480, 780], [840, 1080]] })
  end
  let(:person) { connection.connection_calendars.create!(account: account, external_id: 'person', is_enabled: true) }
  let(:settings) { described_class.new(account) }
  let(:zone) { ActiveSupport::TimeZone['America/Guayaquil'] }
  let(:monday) { Date.new(2030, 1, 7) }

  it 'keeps a legacy calendar unchanged until inheritance is explicitly chosen' do
    calendar
    expect(Calendar::WorkingSchedule.for(person).intervals(monday, zone).size).to eq(1)
    expect(account.reload.settings).not_to have_key('calendar_schedule')
    expect(settings.inherits?(person)).to be(false)
  end

  it 'applies the real general break and closed dates to a new person' do
    calendar
    settings.register!(person)
    expect(Calendar::WorkingSchedule.for(person).intervals(monday, zone).map { |a, b| [a.hour, b.hour] }).to eq([[8, 13], [14, 18]])
    settings.update_general!('closed_dates' => [monday.iso8601])
    expect(Calendar::WorkingSchedule.for(person.reload).intervals(monday, zone)).to be_empty
    expect(person.weekly_intervals).to eq({})
  end

  it 'keeps a custom schedule independent and allows returning to general hours' do
    calendar
    settings.register!(person)
    settings.update_calendar!(person, { weekly_intervals: { '1' => [[600, 720]] } }, inherit: false)
    settings.update_general!('weekly_intervals' => { '1' => [[480, 540]] })
    expect(Calendar::WorkingSchedule.for(person.reload).intervals(monday, zone).map { |a, b| [a.hour, b.hour] }).to eq([[10, 12]])
    settings.update_calendar!(person, {}, inherit: true)
    expect(Calendar::WorkingSchedule.for(person.reload).intervals(monday, zone).map { |a, b| [a.hour, b.hour] }).to eq([[8, 9]])
  end

  it 'does not turn the first person into the general schedule when customizing that person' do
    settings.register!(calendar)
    settings.register!(person)
    settings.update_calendar!(calendar, { weekly_intervals: { '1' => [[600, 720]] } }, inherit: false)
    expect(Calendar::WorkingSchedule.for(person.reload).intervals(monday, zone).size).to eq(2)
    expect(Calendar::WorkingSchedule.new(calendar.reload).intervals(monday, zone).size).to eq(1)
  end

  it 'rejects invalid general hours without changing the saved configuration' do
    settings.register!(calendar)
    before = account.reload.settings.deep_dup
    expect { settings.update_general!('weekly_intervals' => { '1' => [[800, 700]] }) }.to raise_error(ArgumentError)
    expect(account.reload.settings).to eq(before)
  end
end
