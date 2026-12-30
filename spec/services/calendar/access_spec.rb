require 'rails_helper'

RSpec.describe Calendar::Access do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:access) { described_class.new(account: account, user: agent) }

  it 'keeps every existing calendar open to the whole team by default' do
    expect(access.calendars).to include(calendar)
    expect(calendar.calendar_members).to be_empty
  end

  it 'keeps administrators authorized with an empty collaborator list' do
    calendar.update!(all_team_access: false)
    expect(described_class.new(account: account, user: admin).allowed?(calendar)).to be(true)
    expect(access.allowed?(calendar)).to be(false)
  end

  it 'restricts access to explicit collaborators' do
    calendar.update!(all_team_access: false)
    calendar.calendar_members.create!(account: account, user: agent)
    expect(access.allowed?(calendar)).to be(true)
    expect(described_class.new(account: account, user: other_agent).allowed?(calendar)).to be(false)
  end

  it 'keeps the person attending authorized independently of collaborators' do
    calendar.update!(all_team_access: false)
    account.calendar_resources.create!(name: 'Doctor', kind: 'team', user: agent, calendar_connection_calendar: calendar)
    expect(access.allowed?(calendar)).to be(true)
  end

  it 'denies, without raising, an appointment whose calendar row no longer exists' do
    event = build(:calendar_event, account: account, calendar_connection: connection, external_calendar_id: 'removed')
    expect(described_class.new(account: account, user: admin).event_allowed?(event)).to be(false)
    expect(access.event_allowed?(event)).to be(false)
    expect { access.authorize_event!(event) }.to raise_error(Pundit::NotAuthorizedError)
  end

  it 'does not grant access across accounts' do
    expect { described_class.new(account: create(:account), user: agent).calendars }.to raise_error(ActiveRecord::RecordNotFound)
    expect(access.calendars).to contain_exactly(calendar)
  end

  it 'rejects a direct calendar read, availability, update or cancellation before contacting Google' do
    calendar.update!(all_team_access: false)
    engine = Integrations::GoogleCalendar::EventService.new(account: account, user: agent, connection: connection)
    expect(Integrations::GoogleCalendar::Client).not_to receive(:new)
    range = { calendar_id: 'doctor', time_min: Time.current.iso8601, time_max: 1.day.from_now.iso8601 }
    expect { engine.list(**range) }.to raise_error(Pundit::NotAuthorizedError)
    expect { engine.available_slots(calendar_id: 'doctor', from: Time.current, to: 1.day.from_now) }.to raise_error(Pundit::NotAuthorizedError)
    expect { engine.create({ calendar_id: 'doctor', summary: 'Blocked' }) }.to raise_error(Pundit::NotAuthorizedError)
    expect { engine.update('hidden', { calendar_id: 'doctor' }) }.to raise_error(Pundit::NotAuthorizedError)
    expect { engine.destroy('hidden', { calendar_id: 'doctor' }) }.to raise_error(Pundit::NotAuthorizedError)
  end

  describe 'AI access' do
    let(:assistant) { create(:captain_assistant, account: account) }

    it 'preserves existing AI access by default and rechecks after it is switched off' do
      access = described_class.new(account: account, user: assistant)
      expect(access.booking_calendars).to include(calendar)
      access.authorize_booking!(calendar)
      calendar.update!(ai_enabled: false)
      expect(access.booking_calendars).to be_empty
      expect { access.authorize_booking!(calendar) }.to raise_error(Integrations::GoogleCalendar::EventService::CalendarNotEnabled)
      expect(described_class.new(account: account, user: admin).booking_calendars).to include(calendar)
      event = build(:calendar_event, account: account, calendar_connection: connection, external_calendar_id: 'doctor')
      expect(access.event_allowed?(event)).to be(true)
    end

    it 'blocks fresh availability on an already existing engine before any Google request' do
      engine = Integrations::GoogleCalendar::EventService.new(account: account, user: assistant, connection: connection)
      calendar.update!(ai_enabled: false)
      expect(Integrations::GoogleCalendar::Client).not_to receive(:new)
      expect { engine.available_slots(calendar_id: 'doctor', from: Time.current, to: 1.day.from_now) }
        .to raise_error(Integrations::GoogleCalendar::EventService::CalendarNotEnabled)
    end
  end
end
