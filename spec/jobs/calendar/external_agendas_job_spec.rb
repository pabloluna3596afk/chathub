require 'rails_helper'

RSpec.describe Calendar::ExternalAgendasJob do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil').tap { |record| record.enable_features!('calendar_integration') } }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let!(:resource) do
    account.calendar_resources.create!(name: 'Ana', kind: 'external', phone_number: '+593991234567', calendar_connection_calendar: calendar,
                                       external_inbox: channel.inbox, external_notices_enabled: true, external_daily_agenda: true,
                                       external_daily_agenda_minute: 465)
  end

  it 'waits for the configured local time and deduplicates later runs that day' do
    travel_to(Time.iso8601('2030-01-15T07:40:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices).to be_empty
    travel_to(Time.iso8601('2030-01-15T07:45:00-05:00')) { described_class.perform_now }
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices.where(kind: 'daily').count).to eq(1)
  end

  it 'does not enqueue a daily notice while its switch is off' do
    resource.update!(external_daily_agenda: false)
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices).to be_empty
  end
end
