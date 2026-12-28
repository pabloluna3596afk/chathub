require 'rails_helper'

RSpec.describe Calendar::BookingResources do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:user) { create(:user, account: account) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let(:service) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 30, min_notice_minutes: 120, booking_window_days: 7) }
  let(:event) do
    service.calendar_service_resources.create!(account: account, calendar_resource: person)
    connection.calendar_events.create!(account: account, external_calendar_id: 'doctor', google_event_id: 'original',
                                       calendar_service: service, calendar_resource: person, duration_minutes: 30, buffer_minutes: 0,
                                       start_at: '2030-01-16T10:00:00-05:00', end_at: '2030-01-16T10:30:00-05:00')
  end
  let(:booking) { described_class.for_event(event) }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    client = instance_double(Integrations::GoogleCalendar::Client, list_events: [])
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(Integrations::GoogleCalendar::TokenService).to receive(:new)
      .and_return(instance_double(Integrations::GoogleCalendar::TokenService, access_token: 'local'))
  end

  ['2030-01-14T13:00:00-05:00', '2030-01-30T10:00:00-05:00'].each do |value|
    it "F-CIT-04 applies the service limits to a customer or AI move to #{value}" do
      first = Time.iso8601(value)
      expect { booking.ensure_available!(first, first + 30.minutes, user: nil) }
        .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
    end

    it "explicitly permits a team member to move outside the limits to #{value}" do
      first = Time.iso8601(value)
      booking.ensure_available!(first, first + 30.minutes, user: user)
      expect(booking.limits_overridden).to be(true)
    end
  end

  it 'F-CIT-04 never permits a team member to move into the past' do
    first = Time.iso8601('2030-01-14T10:00:00-05:00')
    expect { booking.ensure_available!(first, first + 30.minutes, user: user) }
      .to raise_error(Integrations::GoogleCalendar::EventService::InvalidRange)
  end
end
