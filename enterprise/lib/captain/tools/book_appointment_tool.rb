class Captain::Tools::BookAppointmentTool < Captain::Tools::BaseAppointmentTool
  description 'Book an appointment for the customer. Only call it after the customer has explicitly said yes to ONE specific ' \
              'time that check_availability returned; then pass customer_confirmed true and that exact start value. If contact ' \
              'details are missing the tool says which to ask for.'
  parameter :start, type: 'string',
                    description: 'The start of the time the customer confirmed: the exact value from check_availability or from the pending ' \
                                 'confirmation in your instructions, or the customer\'s button reply text unchanged ' \
                                 '(e.g. "Sí, reservar · jue 1 oct · 11:30"). A typed yes ("Sí", "dale") stands for the time you just proposed: ' \
                                 'pass that exact start'
  parameter :customer_confirmed, type: 'boolean', description: 'true only if the customer explicitly confirmed this exact time', required: false
  parameter :name, type: 'string', description: "The customer's full name, only if the tool asked for it", required: false
  parameter :phone, type: 'string', description: "The customer's phone with country code, only if the tool asked for it", required: false
  parameter :email, type: 'string', description: "The customer's email, only if the tool asked for it", required: false
  parameter :reason, type: 'string', description: 'Short reason for the appointment, used as its title (optional)', required: false
  parameter :calendar_service_id, type: 'integer', required: false, description: 'The service id from check_availability.'
  parameter :calendar_resource_id, type: 'integer', required: false, description: 'The person id from check_availability.'
  parameter :calendar_place_id, type: 'integer', required: false, description: 'The place id from check_availability.'

  def perform(tool_context, start:, customer_confirmed: false, **attributes)
    conversation, error = conversation_for(tool_context)
    return error if error
    return translate('confirm_required') unless customer_confirmed?(customer_confirmed)

    given = attributes.slice(*Captain::AppointmentSelection::KEYS).compact
    resolved = resolve_confirmed_start(conversation, tool_context, start, kind: :book, given: { selection: given })
    return start_refusal(resolved, start) if resolved.nil? || resolved[:error]

    book_confirmed(conversation, tool_context, resolved.merge(selection: given.merge(resolved[:selection])), attributes)
  rescue StandardError => e
    calendar_error_message(e)
  end

  private

  # The customer agreed to this time: the service question, the missing contact details, then the booking.
  def book_confirmed(conversation, tool_context, resolved, attributes)
    question = prepare_service_selection(conversation, tool_context, resolved[:selection])
    return question if question

    contact = conversation.contact
    contact_error = complete_appointment_contact(contact, attributes, 'missing_details')
    remember_accepted(conversation, tool_context, resolved, :book) if contact_error
    contact_error || book(conversation, tool_context, contact, resolved, attributes[:reason])
  end

  def book(conversation, tool_context, contact, resolved, reason)
    start_at = resolved[:start_at]
    return translate('outside_window', days: booking_policy.booking_window_days) unless within_booking_limits?(start_at)

    end_at = start_at + (@booking_selection&.service&.duration_minutes || settings.slot_duration_minutes).minutes
    booked = create_event(booking_params(conversation, contact, start_at, end_at, reason))
    booking_confirmation(conversation, tool_context, booked)
  end

  def booking_confirmation(conversation, tool_context, booked)
    contact = conversation.contact
    start_at = Time.iso8601(booked.fetch(:start))
    log_tool_usage('book_appointment', conversation_id: conversation.id, start: start_at.iso8601)
    schedule_reminders(conversation, booked)
    Captain::QuickReplies.forget_confirmations(conversation)
    text = appointment_notice_text(conversation, booked, :booking) ||
           translate(contact.email.present? ? 'booked_with_invite' : 'booked', time: format_time(start_at), email: contact.email)
    [text, confirmation_hint(conversation, tool_context, booked[:id], start_at)].compact.join(' ')
  end

  # A failure after the Google event was created (the activity note, the notification...) must not turn the reply
  # into "calendar unavailable": if the event is recorded the booking happened, so it is confirmed and the failure
  # reported. Only a failure before the event exists reaches the customer as a calendar problem.
  def create_event(params)
    return Calendar::ServiceBooking.new(account: @assistant.account, user: @assistant).create(params) if @booking_selection

    event_service.create(params, enforce_hours: true)
  rescue StandardError => e
    record = @assistant.account.calendar_events.kept.find_by(
      idempotency_key: params[:idempotency_key], contact_id: params[:contact_id],
      start_at: Time.iso8601(params[:start]), end_at: Time.iso8601(params[:end])
    )
    raise if record.blank?

    report_side_failure(e)
    Integrations::GoogleCalendar::EventService.payload_from_record(record)
  end

  # The reminders of what Captain books are scheduled in Chatwoot. Scheduling twice for the same event, as a
  # retried call does, creates nothing new.
  def schedule_reminders(conversation, booked)
    return unless settings.any_reminder_enabled?

    record = @assistant.account.calendar_events.find_by(calendar_connection_id: booked[:connection_id],
                                                        external_calendar_id: booked[:calendar_id], google_event_id: booked[:id])
    Captain::AppointmentReminders::Scheduler.schedule(record, assistant: @assistant, conversation: conversation) if record
  rescue StandardError => e
    report_side_failure(e)
  end

  # The confirmation is always the model's own reply (one message, free inside the 24 h window), with [Cambiar hora]
  # [Cancelar cita] buttons when the channel has them.
  def confirmation_hint(conversation, tool_context, event_id, start_at)
    values = %w[change_time cancel].index_with { |button| labelled_with_time(button, start_at) }
    items = values.map { |button, value| button_item(button, value) }
    choices = values.to_h { |button, value| [value, appointment_choice(event_id, button)] }
    buttons = offer_buttons(conversation, tool_context, items, choices)
    translate(buttons ? 'confirmation_buttons_hint' : 'confirmation_text_hint')
  rescue StandardError => e
    report_side_failure(e)
  end

  def booking_params(conversation, contact, start_at, end_at, reason)
    {
      **(@booking_selection ? @booking_selection.attributes : {}),
      calendar_id: calendar_id,
      summary: @booking_selection ? nil : reason.presence || translate('default_title', name: contact.name),
      start: start_at.iso8601,
      end: end_at.iso8601,
      contact_id: contact.id,
      conversation_id: conversation.display_id,
      attendee_email: contact.email.presence,
      idempotency_key: idempotency_key(conversation, start_at, end_at),
      # The customer said yes to this exact time in the chat, so it is confirmed (the reminders then only offer to change or cancel).
      appointment_status: 'confirmed'
    }
  end

  # The same conversation booking the same slot twice is the same booking, so a retry of the
  # call returns the existing event instead of creating a second one.
  def idempotency_key(conversation, start_at, end_at)
    resource = @booking_selection ? @booking_selection.attributes.values : [connection.id, calendar_id]
    "captain-#{Digest::SHA256.hexdigest([conversation.id, *resource, start_at.to_i, end_at.to_i].join('|'))[0, 32]}"
  end
end
