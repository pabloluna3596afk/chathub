module Captain::Tools::ServiceAppointmentSupport
  def execute(tool_context, **params)
    return Calendar::ExternalNotices::Templates.text('sandbox_blocked', @assistant.account) if tool_context.state[:source].present?

    super
  end

  private

  def booking_calendar_configured?
    service_booking_enabled? || super
  end

  def booking_limits(event: @moving)
    now = Time.current.in_time_zone(zone)
    policy = booking_policy(event)
    [now + policy.min_notice_minutes.minutes, now + policy.booking_window_days.days]
  end

  def within_booking_limits?(start_at, event: nil)
    earliest, latest = booking_limits(event: event)
    start_at.between?(earliest, latest)
  end

  def appointment_minutes(event)
    return @booking_selection.service.duration_minutes if @booking_selection && !event

    super
  end

  def unavailable_reason(start_at, minutes, event: nil)
    return resource_unavailable_reason(start_at, minutes, event) if @booking_selection || event&.dig(:calendar_service_id)

    super
  end

  def service_booking_enabled?
    @assistant.account.calendar_services.exists?
  end

  def prepare_service_selection(conversation, tool_context, attributes)
    @booking_selection = nil
    return unless service_booking_enabled?

    attributes = attributes.merge(selection_from_message(conversation, tool_context))
    @booking_selection = Captain::AppointmentSelection.new(@assistant.account, attributes)
    return if @booking_selection.ready?

    service_selection_question(conversation, tool_context)
  end

  def selection_from_message(conversation, tool_context)
    message_id = tool_context.state[:responding_to_message_id]
    message = conversation.messages.find_by(id: message_id) if message_id
    selection_metadata(Captain::QuickReplies.choice(conversation, message&.content))
  end

  def selection_metadata(choice)
    (choice || {}).slice(*Captain::AppointmentSelection::KEYS.map(&:to_s)).symbolize_keys
  end

  def service_selection_question(conversation, tool_context)
    options = @booking_selection.options
    return translate('no_calendar') if options.empty?

    offer_selection_buttons(conversation, tool_context, options)
    translate('selection_question', question: translate("selection_#{@booking_selection.question}"),
                                    options: options.map { |item| "#{item[:name]} (#{selection_parameter}=#{item[:id]})" }.join('; '))
  end

  def offer_selection_buttons(conversation, tool_context, options)
    by_name = options.group_by { |item| item[:name].to_s.squish.truncate(200) }
    choices = by_name.transform_values do |items|
      # Two options with the same name cannot be told apart from the reply text: not guessed.
      items.one? ? @booking_selection.attributes.stringify_keys.merge(selection_parameter => items.first[:id]) : Captain::QuickReplies::AMBIGUOUS
    end
    items = by_name.keys.map { |name| Captain::QuickReplies.item(name.truncate(20), name) }
    offer_buttons(conversation, tool_context, items, choices)
  end

  def complete_appointment_contact(contact, attributes, missing_key)
    error = fill_contact(contact, **attributes.slice(:name, :phone, :email))
    return error if error

    missing = missing_contact_fields(contact)
    translate(missing_key, fields: missing_fields_text(missing.first(1))) if missing.any?
  end

  def selection_parameter
    { 'service' => 'calendar_service_id', 'person' => 'calendar_resource_id', 'place' => 'calendar_place_id' }.fetch(@booking_selection.question)
  end

  def booking_policy(event = nil)
    return @booking_selection.service if @booking_selection
    return @assistant.account.calendar_services.find(event[:calendar_service_id]) if event&.dig(:calendar_service_id)

    settings
  end

  def resource_unavailable_reason(start_at, minutes, event)
    slots = if event
              event_service_for(event).available_slots_for_event(
                event_id: event[:id], calendar_id: event[:calendar_id], from: start_at,
                to: start_at + (minutes + event.fetch(:buffer_minutes, 0)).minutes
              )
            else
              @booking_selection.available_slots(from: start_at, to: start_at + (minutes + @booking_selection.service.buffer_minutes).minutes,
                                                 user: @assistant)
            end
    [:slot_busy, {}] unless slots.any? { |slot| Time.iso8601(slot[:start]) == start_at }
  end

  def service_available_slots(first, last)
    last = [last, first + Calendar::ServiceAvailability::MAX_RANGE].min
    @booking_selection.available_slots(from: first, to: last, user: @assistant)
  end
end
