class Captain::Tools::ProposeAppointmentTool < Captain::Tools::BaseAppointmentTool
  description 'Call it right before asking the customer to confirm ONE specific time, either to book it or to move an existing ' \
              'appointment. It checks the time is still free and attaches the confirmation buttons to your reply. It never books: ' \
              'only an explicit yes from the customer does, through book_appointment or reschedule_appointment. For a new ' \
              'appointment it first checks the customer\'s contact details: when some are missing it says which, and you ask for ' \
              'them BEFORE proposing the time (then call it again with them).'
  parameter :start, type: 'string',
                    description: 'The time you are proposing: the exact start value from check_availability, or the customer\'s button reply text ' \
                                 'unchanged (e.g. "jue 1 oct · 11:30")'
  parameter :event_id, type: 'string', required: false,
                       description: 'Only when moving an existing appointment: its id from appointment_list, or the reply "Cambiar hora" unchanged'
  parameter :name, type: 'string', description: "The customer's full name, only if the tool asked for it", required: false
  parameter :phone, type: 'string', description: "The customer's phone with country code, only if the tool asked for it", required: false
  parameter :email, type: 'string', description: "The customer's email, only if the tool asked for it", required: false
  parameter :calendar_service_id, type: 'integer', required: false, description: 'The service id from check_availability.'
  parameter :calendar_resource_id, type: 'integer', required: false, description: 'The person id from check_availability.'
  parameter :calendar_place_id, type: 'integer', required: false, description: 'The place id from check_availability.'

  def perform(tool_context, start:, event_id: nil, **attributes)
    conversation, error = conversation_for(tool_context, maintenance: true)
    return error if error

    Captain::AppointmentProposal.clear(conversation)

    resolved = resolve_start(conversation, start)
    return start_error(start) if resolved.nil?

    start_at = resolved[:start_at]
    event_ref = resolve_event_id(conversation, event_id) || resolved[:event_id]
    event = own_event(conversation, event_ref)
    error = prepare_proposal(conversation, tool_context, resolved, event, attributes) || proposal_error(conversation, event, start_at)
    return error if error

    proposal(conversation, tool_context, start_at, event)
  rescue ActiveRecord::RecordNotFound
    translate('not_found')
  rescue StandardError => e
    calendar_error_message(e)
  end

  private

  def prepare_proposal(conversation, tool_context, resolved, event, attributes)
    unless event
      selection = attributes.slice(*Captain::AppointmentSelection::KEYS).compact.merge(resolved[:selection])
      question = prepare_service_selection(conversation, tool_context, selection)
      return question if question
      return translate('no_calendar') unless booking_calendar_configured?
    end
    return complete_appointment_contact(conversation.contact, attributes, 'missing_before_proposing') unless event

    fill_contact(conversation.contact, **attributes.slice(:name, :phone, :email))
  end

  def own_event(conversation, event_id)
    return if event_id.blank?

    own_appointments(conversation, conversation.contact).find { |item| item[:id] == event_id.to_s } || raise(ActiveRecord::RecordNotFound)
  end

  def proposal_error(_conversation, event, start_at)
    return translate('outside_window', days: booking_policy(event).booking_window_days) unless within_booking_limits?(start_at, event: event)

    minutes = @booking_selection&.service&.duration_minutes || appointment_minutes(event)
    reason, options = unavailable_reason(start_at, minutes, event: event)
    translate(reason, **options) if reason
  end

  def proposal(conversation, tool_context, start_at, event)
    yes_button = event ? 'yes_reschedule' : 'yes_book'
    yes_value = readable_value(labelled_with_time(yes_button, start_at))
    items = [button_item(yes_button, yes_value), button_item('other_time', translate('buttons.other_time'))]
    choice = { 'start' => start_at.iso8601, 'contact_id' => conversation.contact_id }.merge(event ? { 'event_id' => event[:id] } : {})
    choice.merge!(@booking_selection.attributes.stringify_keys) if @booking_selection
    buttons = offer_buttons(conversation, tool_context, items, { yes_value => choice })
    Captain::AppointmentProposal.record(conversation, choice, value: yes_value, responding_to: tool_context.state[:responding_to_message_id])
    log_tool_usage('propose_appointment', conversation_id: conversation.id, start: start_at.iso8601)
    translate("#{event ? 'propose_reschedule' : 'propose'}_#{buttons ? 'buttons' : 'text'}",
              time: proposed_subject(start_at), yes: translate("buttons.#{yes_button}"), other: translate('buttons.other_time'))
  end

  # "jue 1 oct, 11:30 (Consulta · Ana)": the confirmation names the service and the person when there are any.
  def proposed_subject(start_at)
    selection = @booking_selection
    names = [selection&.service&.name, selection&.person&.name].compact
    names.empty? ? format_time(start_at) : "#{format_time(start_at)} (#{names.join(' · ')})"
  end
end
