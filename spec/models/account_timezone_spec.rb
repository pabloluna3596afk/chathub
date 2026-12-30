require 'rails_helper'

RSpec.describe Account do
  describe '#timezone' do
    [nil, ''].each do |unset|
      it "defaults #{unset.inspect} to the zone shown in account settings without writing settings" do
        account = build(:account, reporting_timezone: unset)
        expect(account.timezone.tzinfo.name).to eq('America/Guayaquil')
        expect(account.reporting_timezone).to eq(unset)
      end
    end

    {
      'America/Guayaquil' => '2026-12-28 19:30 -0500',
      'America/Mexico_City' => '2026-12-28 18:30 -0600',
      'Europe/Madrid' => '2026-12-29 01:30 +0100',
      'UTC' => '2026-12-29 00:30 +0000'
    }.each do |zone, local|
      it "shares #{zone} across calendar, reports, variables and Copilot at midnight" do
        account = build(:account, reporting_timezone: zone)
        expect(Time.iso8601('2026-12-29T00:30:00Z').in_time_zone(account.timezone).strftime('%Y-%m-%d %H:%M %z')).to eq(local)
        expect(Integrations::GoogleCalendar::Timezone.for(account)).to eq(account.timezone)
        expect(Reports::PanelDateRange.timezone(account)).to eq(account.timezone)
        expect(Variables::ContextFactory.timezone(account)).to eq(account.timezone.tzinfo.name)
        expect(account.report_time_zone).to eq(account.timezone.tzinfo.name) if ChatwootApp.enterprise?
      end
    end

    {
      'America/Guayaquil' => [-18_000, -18_000],
      'America/Mexico_City' => [-21_600, -21_600],
      'Europe/Madrid' => [3600, 7200],
      'UTC' => [0, 0]
    }.each do |zone_name, offsets|
      it "uses winter and summer rules for #{zone_name}" do
        zone = build(:account, reporting_timezone: zone_name).timezone
        expect([zone.local(2026, 1, 15).utc_offset, zone.local(2026, 7, 15).utc_offset]).to eq(offsets)
      end
    end

    it 'uses a 23 hour civil day on the Madrid spring transition and 25 hours in autumn' do
      zone = build(:account, reporting_timezone: 'Europe/Madrid').timezone
      expect(zone.local(2026, 3, 30) - zone.local(2026, 3, 29)).to eq(23.hours)
      expect(zone.local(2026, 10, 26) - zone.local(2026, 10, 25)).to eq(25.hours)
    end

    it 'keeps both occurrences of the repeated Madrid hour as separate instants' do
      zone = build(:account, reporting_timezone: 'Europe/Madrid').timezone
      times = %w[2026-10-25T00:30:00Z 2026-10-25T01:30:00Z].map { |value| Time.iso8601(value).in_time_zone(zone) }
      expect(times.map { |time| time.strftime('%H:%M') }).to eq(['02:30', '02:30'])
      expect(times.map(&:utc_offset)).to eq([7200, 3600])
    end

    it 'never rewrites a stored task instant when the display zone changes' do
      conversation = create(:conversation)
      task = InternalTask.create!(conversation: conversation, title: 'Timezone check',
                                  created_by: create(:user, account: conversation.account), due_at: Time.iso8601('2026-12-29T00:30:00Z'))
      task.account.update!(reporting_timezone: 'America/Guayaquil')
      expect(task.reload.due_at.utc.iso8601).to eq('2026-12-29T00:30:00Z')
      expect(task.due_at.in_time_zone(task.account.timezone).strftime('%Y-%m-%d %H:%M')).to eq('2026-12-28 19:30')
    end
  end
end
