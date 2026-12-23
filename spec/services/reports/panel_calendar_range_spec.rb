require 'rails_helper'

RSpec.describe Reports::PanelCalendarRange do
  it 'distinguishes Monday-to-today from seven rolling days in the panel timezone' do
    now = Time.utc(2026, 12, 19, 2)
    week = described_class.resolve({ 'date_preset' => 'this_week' }, timezone: 'America/Guayaquil', now: now)
    rolling = described_class.resolve({ 'date_preset' => 'last_7_days' }, timezone: 'America/Guayaquil', now: now)
    expect(week).to eq([Time.utc(2026, 12, 14, 5), Time.utc(2026, 12, 19, 5)])
    expect(rolling.first).to eq(Time.utc(2026, 12, 12, 5))
    expect(rolling.last).to eq(week.last)
  end

  it 'keeps the calendar week on Monday across a DST transition' do
    first, last = described_class.resolve({ 'date_preset' => 'this_week' }, timezone: 'America/New_York', now: Time.utc(2026, 3, 8, 16))
    expect(first).to eq(Time.utc(2026, 3, 2, 5))
    expect(last).to eq(Time.utc(2026, 3, 9, 4))
  end

  it 'resolves once in the specified zone and uses an exclusive next local day across DST' do
    first, last = described_class.resolve({ 'date_preset' => 'last_7_days' }, timezone: 'America/New_York', now: Time.utc(2026, 3, 9, 2))
    expect(first).to eq(Time.utc(2026, 3, 2, 5))
    expect(last).to eq(Time.utc(2026, 3, 9, 4))
  end

  %w[UTC America/Guayaquil].each do |zone|
    it "keeps today and yesterday as complete calendar windows in #{zone}" do
      now = Time.utc(2026, 12, 11, 12)
      today = described_class.resolve({ 'date_preset' => 'today' }, timezone: zone, now: now)
      yesterday = described_class.resolve({ 'date_preset' => 'yesterday' }, timezone: zone, now: now)
      expect(yesterday.last).to eq(today.first)
      expect(today.last - today.first).to eq(24.hours)
    end
  end

  it 'ends a day without midnight exactly where the next one starts' do
    zone = ActiveSupport::TimeZone['America/Santiago']
    first, last = described_class.resolve({ 'date_preset' => 'today' }, timezone: zone.name, now: zone.local(2026, 9, 6, 12))
    expect(first).to eq(zone.local(2026, 9, 6, 1))
    expect(last).to eq(zone.local(2026, 9, 7))
  end
end
