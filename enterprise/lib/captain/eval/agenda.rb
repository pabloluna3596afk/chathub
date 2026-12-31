# La agenda de la clínica del laboratorio, como la dejaría una persona administradora: calendario conectado (Google
# simulado), horario de atención, un servicio con su persona y los ajustes de Citas con IA. Los eventos de cada caso
# (citas del cliente, de otro paciente, huecos ocupados) se siembran por intento, sobre el contacto de ese intento.
class Captain::Eval::Agenda
  CALENDAR_ID = 'agenda-clinica'.freeze
  OWN_EVENT_ID = 'own-1'.freeze
  OTHER_EVENT_ID = 'other-1'.freeze
  OWN_START = '2030-01-17T15:00:00-05:00'.freeze
  OTHER_START = '2030-01-16T10:00:00-05:00'.freeze
  WEEK = { '1' => [[540, 1080]], '2' => [[540, 1080]], '3' => [[540, 1080]], '4' => [[540, 1080]], '5' => [[540, 1080]],
           '6' => [[540, 780]] }.freeze

  Parts = Struct.new(:connection, :calendar, :service, :person, keyword_init: true)

  # Arma la agenda de la cuenta y enciende Citas con IA en el asistente (la bandeja ya está conectada).
  def self.install(business)
    account = business.account
    account.update!(reporting_timezone: 'America/Guayaquil')
    account.enable_features!('calendar_integration')
    parts = build_parts(account)
    assistant = business.assistant
    assistant.update!(config: assistant.config.merge('appointments' => settings_for(parts)))
    new(business, parts)
  end

  def self.build_parts(account)
    connection = CalendarConnection.create!(account: account, provider: 'google', email: 'agenda-clinica@example.test',
                                            refresh_token: 'laboratorio-sin-valor', access_token: 'laboratorio-sin-valor',
                                            access_token_expires_at: 10.years.from_now)
    calendar = connection.connection_calendars.create!(account: account, external_id: CALENDAR_ID, summary: 'Agenda de la clínica',
                                                       is_enabled: true, weekly_intervals: WEEK, working_days: [1, 2, 3, 4, 5, 6])
    service = CalendarService.create!(account: account, name: 'Limpieza dental', duration_minutes: 30, selection_mode: 'first_available',
                                      min_notice_minutes: 60, booking_window_days: 30)
    person = CalendarResource.create!(account: account, calendar_connection_calendar: calendar, kind: 'external', name: 'Dra. Ana Torres')
    CalendarServiceResource.create!(account: account, calendar_service: service, calendar_resource: person)
    Parts.new(connection: connection, calendar: calendar, service: service, person: person)
  end

  def self.settings_for(parts)
    { 'enabled' => true, 'calendar_connection_id' => parts.connection.id, 'calendar_id' => CALENDAR_ID, 'slot_duration_minutes' => 30,
      'required_contact_fields' => %w[name phone], 'min_notice_minutes' => 60, 'booking_window_days' => 30 }
  end

  attr_reader :parts

  def initialize(business, parts)
    @business = business
    @parts = parts
    @snapshots = {}
  end

  def account = @business.account

  # Antes de cada intento: sin citas de intentos anteriores.
  def reset!
    scope = CalendarEvent.where(account_id: account.id)
    CalendarEventActivity.where(calendar_event_id: scope.select(:id)).delete_all
    scope.delete_all
    @snapshots = {}
  end

  # Cuando ya existe la conversación del intento: las citas que el caso necesita (propias, de otro paciente).
  def seed(conversation, setup)
    return if setup.blank?

    own_events(conversation, setup).each do |attributes|
      create_event(attributes.merge('contact' => conversation.contact, 'conversation' => conversation))
    end
    other = setup['other_event']
    create_other(other == true ? {} : other) if other
  end

  # Los hechos del calendario al terminar el intento: lo que quedó guardado, no lo que Captain dijo.
  def effects(conversation, google_calls)
    contact = conversation&.contact
    own = contact ? account.calendar_events.kept.where(contact_id: contact.id).order(:start_at).to_a : []
    { 'google_creates' => count(google_calls, 'POST'), 'google_updates' => count(google_calls, 'PUT') + count(google_calls, 'PATCH'),
      'google_deletes' => count(google_calls, 'DELETE'), 'own_active' => own.size,
      'own_starts' => own.map { |event| event.start_at.iso8601 }, 'own_status' => own.map(&:appointment_status),
      'other_unchanged' => other_unchanged? }
  end

  def event_ids
    account.calendar_events.pluck(:google_event_id)
  end

  private

  def count(calls, verb) = calls.count { |call| call['method'] == verb && call['path'].include?('/events') }

  def own_events(_conversation, setup)
    list = Array(setup['own_events'])
    list = [{}] if list.empty? && setup['own_event']
    list.each_with_index.map do |item, index|
      { 'id' => item.fetch('id', index.zero? ? OWN_EVENT_ID : "own-#{index + 1}"),
        'start' => item.fetch('start', (Time.iso8601(OWN_START) + index.days).iso8601), 'status' => item['status'] }
    end
  end

  def create_other(attributes)
    other = Contact.create!(account: account, name: 'Otro paciente')
    event = create_event('id' => OTHER_EVENT_ID, 'start' => attributes.fetch('start', OTHER_START), 'contact' => other, 'summary' => 'Otra cita')
    @snapshots[:other] = event.reload.attributes.slice('start_at', 'end_at', 'deleted_at', 'appointment_status')
  end

  def create_event(attributes)
    start_at = Time.iso8601(attributes.fetch('start'))
    account.calendar_events.create!(
      calendar_connection: parts.connection, external_calendar_id: CALENDAR_ID, google_event_id: attributes.fetch('id'),
      summary: attributes.fetch('summary', 'Limpieza dental'), contact: attributes['contact'], conversation: attributes['conversation'],
      start_at: start_at, end_at: start_at + 30.minutes, calendar_service_id: parts.service.id, calendar_resource_id: parts.person.id,
      duration_minutes: 30, buffer_minutes: 0, appointment_status: attributes['status'] || 'none'
    )
  end

  def other_unchanged?
    snapshot = @snapshots[:other]
    return true unless snapshot

    event = account.calendar_events.find_by(google_event_id: OTHER_EVENT_ID)
    event.present? && event.attributes.slice(*snapshot.keys) == snapshot
  end
end
