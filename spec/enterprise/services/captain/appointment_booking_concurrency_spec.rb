require 'rails_helper'

# two customers confirm the same person and time at the same moment (two real threads): only one is booked.
# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::Tools::BookAppointmentTool, 'concurrent bookings', :customer_agreed do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:person) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let(:service) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 45, buffer_minutes: 10) }
  let(:assistant) do
    create(:captain_assistant, account: account, config: { 'appointments' => {
             'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => 'doctor',
             'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
           } })
  end
  let(:inbox) { create(:inbox, account: account) }
  let(:start) { '2030-01-15T10:05:00-05:00' }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    service.calendar_service_resources.create!(account: account, calendar_resource: person)
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive_messages(free_busy: { 'doctor' => [] }, list_events: [], get_event: { 'attendees' => [] })
    allow(client).to receive(:create_event) do |**attributes|
      sleep 0.3
      { 'id' => SecureRandom.hex(8), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  it 'books exactly one of two simultaneous confirmations and tells the other the time is taken' do
    contexts = Array.new(2) do |index|
      contact = create(:contact, account: account, name: "Cliente #{index}", email: "c#{index}@example.com")
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      Struct.new(:state).new({ conversation: { id: conversation.id } })
    end
    gate = Queue.new
    results = Queue.new
    threads = contexts.map do |context|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Timeout.timeout(30) { gate.pop }
          results << described_class.new(assistant).perform(context, start: start, customer_confirmed: true)
        end
      end
    end
    2.times { gate << true }
    threads.each { |thread| thread.join(40) }
    outcomes = Array.new(2) { results.pop(timeout: 5) }

    expect(account.calendar_events.kept.count).to eq(1)
    expect(outcomes.count { |text| text.to_s.include?(I18n.t('captain.appointments.slot_busy', locale: 'es')) }).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
