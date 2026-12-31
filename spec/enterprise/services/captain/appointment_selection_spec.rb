require 'rails_helper'

RSpec.describe Captain::AppointmentSelection do
  let!(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:person) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:service) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 45, buffer_minutes: 10) }
  let!(:assistant) do
    create(:captain_assistant, account: account, config: { 'appointments' => {
             'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => calendar.external_id,
             'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
           } })
  end
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Camila', email: 'camila@example.com') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:start) { '2030-01-15T10:05:00-05:00' }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    service.calendar_service_resources.create!(account: account, calendar_resource: person)
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:free_busy).and_return('doctor' => [])
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(8), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    allow(client).to receive(:update_event) do |**attributes|
      { 'id' => attributes[:event_id], 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
    allow(client).to receive(:get_event).and_return('attendees' => [])
    allow(client).to receive(:delete_event).and_return({})
  end

  it 'asks only for service before asking for a person' do
    account.calendar_services.create!(name: 'Otra', duration_minutes: 30)
    result = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context)
    expect(result).to include('¿Qué servicio necesitas?', "calendar_service_id=#{service.id}")
    expect(result).not_to include('¿Con quién')
    expect(client).not_to have_received(:free_busy)
  end

  it 'asks for the person when customer choice has several people' do
    other = account.calendar_resources.create!(name: 'Luis', kind: 'team', calendar_connection_calendar: calendar)
    service.calendar_service_resources.create!(account: account, calendar_resource: other)
    result = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context)
    expect(result).to include('¿Con quién quieres tu cita?', "calendar_resource_id=#{other.id}")
    expect(client).not_to have_received(:free_busy)
  end

  it 'retries the same booking without another Google write' do
    tool = Captain::Tools::BookAppointmentTool.new(assistant)
    2.times { tool.perform(context, start: start, customer_confirmed: true) }
    expect(account.calendar_events.count).to eq(1)
    expect(client).to have_received(:create_event).once
  end

  it 'does not save without explicit customer confirmation' do
    Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: start)
    expect(account.calendar_events).to be_empty
    expect(client).not_to have_received(:create_event)
  end

  it 'prevents a second customer booking the same person and time' do
    Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: start, customer_confirmed: true)
    other = create(:conversation, account: account, inbox: inbox)
    other_context = Struct.new(:state).new({ conversation: { id: other.id } })
    result = Captain::Tools::BookAppointmentTool.new(assistant).perform(other_context, start: start, customer_confirmed: true)
    expect(result).to include(I18n.t('captain.appointments.slot_busy', locale: 'es'))
    expect(account.calendar_events.count).to eq(1)
    expect(client).to have_received(:create_event).once
  end

  it 'rejects a foreign service before reading or writing Google' do
    foreign_service = create(:account).calendar_services.create!(name: 'Private', duration_minutes: 30)
    Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context, calendar_service_id: foreign_service.id)
    expect(client).not_to have_received(:free_busy)
    expect(client).not_to have_received(:create_event)
  end

  it 'does not bypass disabled services by booking through the legacy calendar' do
    service.update!(active: false)
    result = Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: start, customer_confirmed: true)
    expect(result).to eq(I18n.t('captain.appointments.no_calendar', locale: account.locale))
    expect(client).not_to have_received(:create_event)
  end

  it 'uses the current service booking window rather than the legacy default' do
    service.update!(booking_window_days: 60)
    Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: '2030-02-05T10:05:00-05:00', customer_confirmed: true)
    expect(account.calendar_events.count).to eq(1)
  end

  it 'blocks appointment tool writes in playground even with a real conversation id' do
    context.state[:source] = 'playground'
    result = Captain::Tools::BookAppointmentTool.new(assistant).execute(context, start: start, customer_confirmed: true)
    expect(result).to include('no puede guardar citas')
    expect(client).not_to have_received(:create_event)
  end

  it 'does nothing while the account has no Calendars feature' do
    account.disable_features!('calendar_integration')
    result = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context)
    expect(result).to eq(I18n.t('captain.appointments.disabled', locale: account.locale))
    expect(client).not_to have_received(:free_busy)
  end

  it 'limits the preview to the chosen calendar' do
    other_calendar = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
    elsewhere = account.calendar_services.create!(name: 'Otro lugar', duration_minutes: 30)
    elsewhere.calendar_service_resources.create!(
      account: account, calendar_resource: account.calendar_resources.create!(name: 'Eva', kind: 'external',
                                                                              calendar_connection_calendar: other_calendar)
    )
    preview = Captain::AppointmentPreview.new(account: account, user: nil)
    scoped = preview.perform(attributes: {}, calendar: calendar, from: start, to: '2030-01-15T11:00:00-05:00')
    expect(scoped[:selection]).to include(calendar_service_id: service.id)
    all = preview.perform(attributes: {}, from: start, to: '2030-01-15T11:00:00-05:00')
    expect(all[:options].pluck(:id)).to contain_exactly(service.id, elsewhere.id)
  end

  context 'with committed records for availability workers' do
    self.use_transactional_tests = false
    include_context 'with an empty database after the example'

    it 'R1 preserves the service and person of an earlier same-time confirmation' do
      other_person = account.calendar_resources.create!(name: 'Luis', kind: 'external', calendar_connection_calendar: calendar)
      other_service = account.calendar_services.create!(name: 'Tratamiento', duration_minutes: 30)
      other_service.calendar_service_resources.create!(account: account, calendar_resource: other_person)
      allow(Captain::QuickReplies).to receive(:supported?).and_return(true)
      Captain::Tools::ProposeAppointmentTool.new(assistant).perform(context, start: start, calendar_service_id: service.id)
      original = Captain::QuickReplies.take(conversation).first.fetch('value')
      Captain::Tools::ProposeAppointmentTool.new(assistant).perform(context, start: start, calendar_service_id: other_service.id)
      Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: original, customer_confirmed: true)
      expect(account.calendar_events.sole).to have_attributes(calendar_service_id: service.id, calendar_resource_id: person.id,
                                                              duration_minutes: 45)
    end

    %w[es en].each do |locale|
      it "completes availability, proposal, booking, move and cancellation in #{locale}" do
        account.update!(locale: locale)
        available = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context, from_date: '2030-01-15', at_time: '10:05')
        expect(available).to include(start, "calendar_service_id=#{service.id}")
        proposal = Captain::Tools::ProposeAppointmentTool.new(assistant).perform(context, start: start)
        expect(proposal).not_to include('translation missing', 'Translation missing')
        result = Captain::Tools::BookAppointmentTool.new(assistant).perform(context, start: start, customer_confirmed: true)
        expect(result).not_to include('translation missing', 'Translation missing')
        event = account.calendar_events.sole
        expect(event).to have_attributes(calendar_service_id: service.id, calendar_resource_id: person.id,
                                         duration_minutes: 45, buffer_minutes: 10, booking_source: 'ai', appointment_status: 'confirmed')
        Captain::Tools::RescheduleAppointmentTool.new(assistant).perform(
          context, event_id: event.google_event_id, new_start: '2030-01-15T12:05:00-05:00', customer_confirmed: true
        )
        expect(event.reload.start_at).to eq(Time.iso8601('2030-01-15T12:05:00-05:00'))
        Captain::Tools::CancelAppointmentTool.new(assistant).perform(context, event_id: event.google_event_id, customer_confirmed: true)
        expect(event.reload.discarded?).to be(true)
      end
    end
    it 'does not ask who when first available is selected' do
      other = account.calendar_resources.create!(name: 'Luis', kind: 'team', calendar_connection_calendar: calendar)
      service.calendar_service_resources.create!(account: account, calendar_resource: other)
      service.update!(selection_mode: 'first_available')
      result = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context, from_date: '2030-01-15', to_date: '2030-01-15')
      expect(result).to include('start=')
      expect(result).not_to include('¿Con quién')
    end

    it 'previews real availability without saving contacts, appointments or messages' do
      counts = [Contact.count, Conversation.count, Message.count, CalendarEvent.count]
      result = Captain::AppointmentPreview.new(account: account, user: nil).perform(
        attributes: {}, from: start, to: '2030-01-15T11:00:00-05:00', start: start
      )
      expect(result).to include(simulation: true, timezone: 'America/Guayaquil')
      expect(result[:would_do]).to include('Agendaría')
      expect([Contact.count, Conversation.count, Message.count, CalendarEvent.count]).to eq(counts)
      expect(client).not_to have_received(:create_event)
    end

    it 'finds the next working day without exceeding the engines query range' do
      calendar.update!(working_days: [1, 2, 3, 4, 5])
      result = Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context, from_date: '2030-01-19', at_time: '10:05')
      expect(result).to include('start=2030-01-21')
      expect(result).not_to include(I18n.t('captain.appointments.invalid_start', locale: account.locale))
    end
  end
end
