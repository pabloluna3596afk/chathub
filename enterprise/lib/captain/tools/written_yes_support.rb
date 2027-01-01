# What the booking and moving tools need to take a typed yes ("Sí", "dale") as the confirmation of the time Captain just proposed.
module Captain::Tools::WrittenYesSupport
  private

  # resolve_start, and when the customer did not tap a button nor the model pass an ISO time but the customer typed a plain yes
  # to the time Captain just proposed (see Captain::AppointmentProposal), that proposal. `kind` is :book or :reschedule.
  # Everything after this (free slot, contact, service, window) is checked as for a tapped button.
  def resolve_confirmed_start(conversation, tool_context, value, kind:, event_id: nil)
    resolved = resolve_start(conversation, value)
    return resolved if resolved || value.to_s.strip.match?(Captain::Tools::BaseAppointmentTool::ISO_START)

    written_yes_start(conversation, tool_context, kind.to_s, event_id)
  end

  def written_yes_start(conversation, tool_context, kind, event_id)
    proposal = Captain::AppointmentProposal.confirmed_by_text(
      conversation, tool_context.state[:responding_to_message_id], kind: kind, accepts: ->(start, text) { plain_yes?(start, text) }
    )
    return unless proposal && same_appointment?(conversation, proposal, event_id)

    start_at = parse_time(proposal['start'])
    start_at && { start_at: start_at, event_id: proposal['event_id'], selection: selection_metadata(proposal), written: true }
  end

  def plain_yes?(start, text)
    start_at = parse_time(start)
    start_at && Captain::WrittenConfirmation.plain_yes?(text, time: start_at, today: Time.current.in_time_zone(zone).to_date,
                                                              locale: @assistant.account.locale)
  end

  # An appointment id the model passed that is another of the customer's own appointments is not the one proposed.
  def same_appointment?(conversation, proposal, event_id)
    given = resolve_event_id(conversation, event_id)
    return true if given.blank? || given == proposal['event_id']

    own_appointments(conversation, conversation.contact).none? { |item| item[:id] == given.to_s }
  end

  # The new time of a move: only a confirmed call may use the proposal of a typed yes.
  def reschedule_start(conversation, tool_context, value, event_id, confirmed)
    return resolve_start(conversation, value) unless confirmed

    resolve_confirmed_start(conversation, tool_context, value, kind: :reschedule, event_id: event_id)
  end

  # The appointment a move acts on: the one of the typed-yes proposal, or the id (or button reply) the model passed.
  def reschedule_event_ref(conversation, resolved, event_id)
    return resolved[:event_id] if resolved[:written]

    resolve_event_id(conversation, event_id) || resolved[:event_id]
  end
end
