require 'rails_helper'

RSpec.describe Reports::PanelCalendarRange do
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
end
