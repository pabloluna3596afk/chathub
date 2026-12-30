class Calendar::ServiceBooking
  def initialize(account:, user:)
    @account = account
    @user = user
  end

  def create(params)
    service = @account.calendar_services.active.find(params.fetch(:calendar_service_id))
    lock = booking_lock(service, params)
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'in_progress') unless lock.acquire

    book_under_lock(service, params, lock)
  rescue Integrations::GoogleCalendar::BookingLock::Lost
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'in_progress')
  ensure
    lock&.release
  end

  def booking_lock(service, params)
    keys = ["service:#{service.id}"]
    keys << "idempotency:#{params[:idempotency_key]}" if params[:idempotency_key].present?
    Integrations::GoogleCalendar::BookingLockGroup.new(account_id: @account.id, calendar_ids: keys)
  end

  def book_under_lock(service, params, lock)
    person, place, existing = selection_for_attempt(service, params)
    candidates(service, person, place).each do |candidate|
      booking = Calendar::BookingResources.new(account: @account, service: service, person: candidate, place: place, event: existing)
      lock.assert_owned!
      result = try_booking(booking, params)
      return result if result
    end
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'resource_busy')
  end

  def try_booking(booking, params)
    calendar = booking.primary_calendar
    engine = Integrations::GoogleCalendar::EventService.new(account: @account, user: @user, connection: calendar.calendar_connection)
    engine.send(:create_with_resources, params.merge(calendar_id: calendar.external_id), booking)
  rescue Integrations::GoogleCalendar::EventService::SlotBusy, Integrations::GoogleCalendar::EventService::CalendarNotEnabled,
         Integrations::GoogleCalendar::EventService::OutsideHours, Integrations::GoogleCalendar::Client::Error
    raise if params[:calendar_resource_id] || booking.person.nil? || engine.booking_write_started

    nil
  end

  def selection_for_attempt(service, params)
    existing = @account.calendar_events.kept.find_by(idempotency_key: params[:idempotency_key]) if params[:idempotency_key].present?
    return selections(service, params) unless existing

    [:calendar_service_id, :calendar_resource_id, :calendar_place_id].each do |key|
      raise Integrations::GoogleCalendar::EventService::InvalidRange if params[key] && params[key] != existing.public_send(key)
    end
    [existing.calendar_resource, existing.calendar_place, existing]
  end

  def selections(service, params)
    person = service.calendar_resources.where.not(kind: 'place').find(params[:calendar_resource_id]) if params[:calendar_resource_id]
    calendars = Calendar::Access.new(account: @account, user: @user).booking_calendars
    [person, service.booking_place(params[:calendar_place_id], calendars: calendars)]
  end

  def candidates(service, person, place)
    return [person] if person

    people = Calendar::Access.new(account: @account, user: @user)
                             .resources(service.calendar_resources.active.where.not(kind: 'place')).order(:id).to_a
    return place_only_candidate(service, place) if people.empty?

    ensure_selection_mode!(service, people)

    counts = @account.calendar_events.kept.where(calendar_resource_id: people.map(&:id)).where('start_at > ?', Time.current)
                     .group(:calendar_resource_id).count
    people.sort_by { |resource| [counts.fetch(resource.id, 0), resource.id] }
  end

  def place_only_candidate(service, place)
    return [nil] if place && service.place_only?

    raise Integrations::GoogleCalendar::EventService::InvalidRange
  end

  def ensure_selection_mode!(service, people)
    raise Integrations::GoogleCalendar::EventService::InvalidRange if people.size > 1 && service.selection_mode_customer_choice?
  end
end
