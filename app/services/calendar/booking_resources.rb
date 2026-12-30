class Calendar::BookingResources
  attr_reader :service, :person, :place, :limits_overridden

  def initialize(account:, service:, person: nil, place: nil, event: nil)
    @account = account
    @service = service
    @person = person
    @place = place
    @event = event
  end

  def self.for_event(event)
    new(account: event.account, service: event.calendar_service, person: event.calendar_resource, place: event.calendar_place, event: event)
  end

  def calendars
    [person, place].compact.map(&:calendar_connection_calendar).uniq(&:id)
  end

  def primary_calendar
    (person || place).calendar_connection_calendar
  end

  def duration_minutes = @event ? @event.duration_minutes : service.duration_minutes
  def buffer_minutes = @event ? @event.buffer_minutes : service.buffer_minutes

  def summary
    return service.name unless person

    "#{service.name} #{I18n.t('integration_apps.calendars.with_provider', name: person.name, locale: @account.locale)}"
  end

  def attributes
    { calendar_service: service, calendar_resource: person, calendar_place: place,
      duration_minutes: duration_minutes, buffer_minutes: buffer_minutes }
  end

  def validate!(start_at, user: nil)
    validate_ownership!
    validate_new_booking! unless @event
    validate_temporal_limits!(start_at, user)
    calendars.each do |calendar|
      Calendar::Access.new(account: @account, user: user).authorize_booking!(calendar)
      validate_calendar!(calendar)
    end
  end

  def ensure_available!(start_at, end_at, user:)
    validate!(start_at, user: user)
    raise Integrations::GoogleCalendar::EventService::InvalidRange unless end_at == start_at + duration_minutes.minutes

    calendars.each do |calendar|
      check_calendar_slot!(calendar, start_at, end_at, user)
    end
  rescue Integrations::GoogleCalendar::EventService::SlotBusy
    # A room may be occupied by another private conversation. No appointment details cross this boundary.
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'resource_busy')
  end

  private

  def validate_ownership!
    invalid = Integrations::GoogleCalendar::EventService::InvalidRange
    raise invalid unless [service, person, place].compact.all? { |item| item.account_id == @account.id }
    raise invalid unless valid_resource_kinds? && calendars.any?
  end

  def valid_resource_kinds?
    (!person || !person.kind_place?) && (!place || place.kind_place?)
  end

  def validate_new_booking!
    invalid = Integrations::GoogleCalendar::EventService::InvalidRange
    raise invalid unless service.reload.active?

    validate_active_resources!
  end

  def validate_temporal_limits!(start_at, user)
    raise Integrations::GoogleCalendar::EventService::InvalidRange if start_at <= Time.current

    within_limits = start_at.between?(Time.current + service.min_notice_minutes.minutes, Time.current + service.booking_window_days.days)
    @limits_overridden = @event.present? && user.is_a?(User) && !within_limits
    return if within_limits || limits_overridden

    raise Integrations::GoogleCalendar::EventService::InvalidRange
  end

  def validate_active_resources!
    [person, place].compact.each do |resource|
      next if resource.reload.active? && service.calendar_resources.exists?(id: resource.id)

      raise Integrations::GoogleCalendar::EventService::InvalidRange
    end
  end

  def validate_calendar!(calendar)
    calendar.reload
    raise Integrations::GoogleCalendar::EventService::CalendarNotEnabled unless calendar.calendar_connection.reload.is_active?
    raise Integrations::GoogleCalendar::EventService::CalendarNotEnabled unless @event || calendar.is_enabled?
  end

  def check_calendar_slot!(calendar, start_at, end_at, user)
    engine = Integrations::GoogleCalendar::EventService.new(account: @account, user: user, connection: calendar.calendar_connection)
    engine.send(:ensure_within_hours!, calendar.external_id, start_at, end_at + buffer_minutes.minutes)
    remote_id = @event&.google_event_id if @event&.external_calendar_id == calendar.external_id
    engine.send(:ensure_slot_available!, calendar.external_id, start_at, end_at + buffer_minutes.minutes,
                except_event_id: remote_id, except_record_id: @event&.id)
  end
end
