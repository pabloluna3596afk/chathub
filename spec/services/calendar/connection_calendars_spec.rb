require 'rails_helper'

RSpec.describe Calendar::ConnectionCalendars do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:connection) do
    create(:calendar_connection, account: account, connected_by: user, access_token: 'local', access_token_expires_at: 1.hour.from_now)
  end
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }

  before do
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_calendars).and_return([{ 'id' => 'primary', 'summary' => 'Business', 'primary' => true }])
  end

  it 'keeps legacy connections unchanged apart from syncing the Google catalog' do
    2.times { described_class.new(connection: connection).perform }
    expect(account.calendar_resources).to be_empty
    expect(connection.connection_calendars.sole.is_enabled?).to be(false)
  end

  it 'makes the three-step setup bookable without asking for another person or calendar' do
    account.update!(settings: account.settings.merge('calendar_setup' => { 'business_type' => 'clinic' }))
    service = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
    2.times { described_class.new(connection: connection).perform }
    person = account.calendar_resources.sole
    expect(person).to have_attributes(kind: 'team', user: user)
    expect(person.calendar_connection_calendar).to have_attributes(is_enabled: true, hour_start: 8, hour_end: 18, working_days: [1, 2, 3, 4, 5])
    expect(service.calendar_resources).to contain_exactly(person)
    expect(WhatsappTemplateSubmission.where(account: account)).to be_empty
  end

  it 'starts a courts business with a place instead of an unnecessary person' do
    account.update!(settings: account.settings.merge('calendar_setup' => { 'business_type' => 'spaces' }))
    service = account.calendar_services.create!(name: 'Court', duration_minutes: 60)
    described_class.new(connection: connection).perform
    expect(account.calendar_resources.sole).to have_attributes(kind: 'place', user: nil)
    expect(service.calendar_resources).to contain_exactly(account.calendar_resources.sole)
  end
end
