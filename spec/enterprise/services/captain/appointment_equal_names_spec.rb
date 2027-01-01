require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::AppointmentSelection, 'with options that share a name' do
  let!(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:ana) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:luis) { account.calendar_resources.create!(name: 'Luis', kind: 'team', calendar_connection_calendar: calendar) }
  let!(:consulta) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 45, buffer_minutes: 10) }
  let!(:limpieza) { account.calendar_services.create!(name: 'Limpieza', duration_minutes: 30) }
  let!(:assistant) do
    create(:captain_assistant, account: account, config: { 'appointments' => {
             'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => 'doctor',
             'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
           } })
  end
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Camila', email: 'camila@example.com') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:check) { Captain::Tools::CheckAvailabilityTool }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [consulta, limpieza].each do |service|
      [ana, luis].each { |person| service.calendar_service_resources.create!(account: account, calendar_resource: person) }
    end
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    allow(Captain::QuickReplies).to receive(:supported?).and_return(true)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive_messages(free_busy: { 'doctor' => [] }, list_events: [], get_event: { 'attendees' => [] })
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(8), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  def availability(**args)
    check.new(assistant).perform(context, from_date: '2030-01-15', to_date: '2030-01-15', **args)
  end

  def incoming(text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text)
  end

  it 'two people with the same name: a button from the earlier offer still books the person it was offered for' do
    twin = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: calendar)
    consulta.calendar_service_resources.create!(account: account, calendar_resource: twin)
    availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    from_ana = Captain::QuickReplies.take(conversation).first['value']
    availability(calendar_service_id: consulta.id, calendar_resource_id: twin.id)
    from_twin = Captain::QuickReplies.take(conversation).first['value']

    expect(from_ana).not_to eq(from_twin)
    expect(Captain::QuickReplies.choice(conversation, from_ana)).to include('calendar_resource_id' => ana.id)
    expect(Captain::QuickReplies.choice(conversation, from_twin)).to include('calendar_resource_id' => twin.id)
  end

  it 'two services with the same name: a button from the earlier offer still books the service it was offered for' do
    twin = account.calendar_services.create!(name: 'Consulta', duration_minutes: 20)
    [ana, luis].each { |person| twin.calendar_service_resources.create!(account: account, calendar_resource: person) }
    availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    long_one = Captain::QuickReplies.take(conversation).first['value']
    availability(calendar_service_id: twin.id, calendar_resource_id: ana.id)

    expect(Captain::QuickReplies.choice(conversation, long_one)).to include('calendar_service_id' => consulta.id)
  end

  it 'shows no internal code and keeps the values under 200 letters and the titles under 20' do
    twin = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: calendar)
    consulta.calendar_service_resources.create!(account: account, calendar_resource: twin)
    availability(calendar_service_id: consulta.id, calendar_resource_id: twin.id)
    items = Captain::QuickReplies.take(conversation)

    expect(items.pluck('value')).to all(match(/Ana \(2\)\z/).and(satisfy { |value| value.length <= 200 && value.exclude?('=') }))
    expect(items.pluck('title').map(&:length)).to all(be <= 20)
  end

  it 'offers the choice again when the person of an earlier button is no longer available, never another one' do
    twin = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: calendar)
    consulta.calendar_service_resources.create!(account: account, calendar_resource: twin)
    availability(calendar_service_id: consulta.id, calendar_resource_id: ana.id)
    from_ana = Captain::QuickReplies.take(conversation).first['value']
    ana.update!(active: false)
    [twin, luis].each { |person| limpieza.calendar_service_resources.find_or_create_by!(account: account, calendar_resource: person) }
    tool_context = Struct.new(:state).new({ conversation: { id: conversation.id }, responding_to_message_id: incoming(from_ana).id })

    text = check.new(assistant).perform(tool_context, from_date: '2030-01-15', to_date: '2030-01-15')
    items = Captain::QuickReplies.take(conversation, responding_to: tool_context.state[:responding_to_message_id])

    expect(items.pluck('value')).to contain_exactly('Consulta · Ana', 'Consulta · Luis')
    expect(text).not_to include("calendar_resource_id=#{ana.id}")
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
