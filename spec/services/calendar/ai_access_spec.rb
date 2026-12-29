require 'rails_helper'

RSpec.describe 'Calendar AI access' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }

  it 'preserves existing AI access by default and rechecks after it is switched off' do
    access = Calendar::Access.new(account: account, user: assistant)
    expect(access.booking_calendars).to include(calendar)
    access.authorize_booking!(calendar)
    calendar.update!(ai_enabled: false)
    expect(access.booking_calendars).to be_empty
    expect { access.authorize_booking!(calendar) }.to raise_error(Integrations::GoogleCalendar::EventService::CalendarNotEnabled)
    expect(Calendar::Access.new(account: account, user: admin).booking_calendars).to include(calendar)
    expect(access.event_allowed?(build(:calendar_event, account: account, calendar_connection: connection, external_calendar_id: 'doctor'))).to be(true)
  end

  it 'blocks fresh availability on an already existing engine before any Google request' do
    engine = Integrations::GoogleCalendar::EventService.new(account: account, user: assistant, connection: connection)
    calendar.update!(ai_enabled: false)
    expect(Integrations::GoogleCalendar::Client).not_to receive(:new)
    expect { engine.available_slots(calendar_id: 'doctor', from: Time.current, to: 1.day.from_now) }
      .to raise_error(Integrations::GoogleCalendar::EventService::CalendarNotEnabled)
  end
end
