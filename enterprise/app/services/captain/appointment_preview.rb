class Captain::AppointmentPreview
  def initialize(account:, user:)
    @account = account
    @user = user
    @zone = Integrations::GoogleCalendar::Timezone.for(account)
  end

  def perform(attributes:, calendar: nil, **options)
    return preview_existing(options) unless options.fetch(:operation, 'book') == 'book'

    selection = Captain::AppointmentSelection.new(@account, attributes, calendar: calendar)
    return base_result.merge(question: selection.question, options: selection.options) unless selection.ready?

    slots = selection.available_slots(from: parse(options.fetch(:from)), to: parse(options.fetch(:to)), user: @user)
    booking_result(selection, slots, options[:start])
  end

  private

  def parse(value)
    Integrations::GoogleCalendar::Timezone.parse(value, zone: @zone)
  end

  def base_result
    { simulation: true, message: Calendar::ExternalNotices::Templates.text('simulation', @account), timezone: @zone.tzinfo.name }
  end

  def booking_result(selection, slots, start)
    result = base_result.merge(selection: selection.attributes, slots: slots.first(3))
    return result unless start

    requested = parse(start)
    slot = slots.find { |item| Time.iso8601(item[:start]) == requested }
    return result.merge(unavailable: true, explanation: I18n.t('captain.appointments.slot_busy', locale: @account.locale)) unless slot

    result.merge(would_do: Calendar::ExternalNotices::Templates.text(
      'would_book', @account, appointment: slot[:summary], date: requested.strftime('%d/%m/%Y'), time: requested.strftime('%H:%M')
    ))
  end

  def preview_existing(options)
    event = @account.calendar_events.kept.find(options.fetch(:calendar_event_id))
    Calendar::Access.new(account: @account, user: @user).authorize_event!(event)
    result = base_result.merge(operation: options.fetch(:operation), appointment: event.summary)
    return result.merge(would_cancel: true) if options[:operation] == 'cancel'

    slots = moving_slots(event, options)
    requested = parse(options[:start]) if options[:start]
    result.merge(slots: slots.first(3), would_reschedule: requested && slots.any? { |slot| Time.iso8601(slot[:start]) == requested })
  end

  def moving_slots(event, options)
    engine = Integrations::GoogleCalendar::EventService.new(account: @account, user: @user, connection: event.calendar_connection)
    engine.available_slots_for_event(event_id: event.google_event_id, calendar_id: event.external_calendar_id,
                                     from: parse(options.fetch(:from)), to: parse(options.fetch(:to)))
  end
end
