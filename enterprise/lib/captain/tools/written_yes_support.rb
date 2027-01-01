# Takes book_appointment and reschedule_appointment through one lock: a time is only booked or moved when the customer agreed to
# exactly that time, whatever start the model passes (an ISO time is not proof of a yes).
#
# It counts when (a) the customer tapped a valid confirmation button, or (b) the customer's message is the plain yes that answers
# the pending proposal (Captain::AppointmentProposal) and start, kind, appointment and selection are the proposal's, or (c) that
# proposal was already accepted and only a contact detail was missing (the tool asked for it and marked it accepted), and the
# customer has not turned it down since. Anything else is not booked: the model must propose the time first.
module Captain::Tools::WrittenYesSupport
  private

  # { start_at:, event_id:, selection:, ... } when the time is confirmed, { error: text } when the lock refuses it, nil when the
  # value is no time at all (a button that expired, an unreadable ISO time).
  def resolve_confirmed_start(conversation, tool_context, value, kind:, given: {})
    message_id = tool_context.state[:responding_to_message_id]
    resolved = resolve_start(conversation, value)
    return resolved if resolved && tapped_confirmation?(conversation, message_id, value, kind)

    proposal = agreed_proposal(conversation, message_id, kind, resolved)
    return proposed_start(proposal, resolved, conversation, given) if proposal

    resolved ? { error: translate('propose_first') } : nil
  end

  # What to tell the model when the time could not be confirmed: the lock's text, or why the start is unreadable.
  def start_refusal(resolved, value)
    resolved ? resolved[:error] : start_error(value)
  end

  # (a) The customer's own message is the tap of a confirmation button (the ones that carry the customer) of this kind.
  def tapped_confirmation?(conversation, message_id, value, kind)
    choice = Captain::QuickReplies.choice(conversation, value)
    return false unless choice&.key?('contact_id') && choice['event_id'].present? == (kind.to_s == 'reschedule')

    Captain::QuickReplies.choice(conversation, current_customer_text(conversation, message_id)) == choice
  end

  def current_customer_text(conversation, message_id)
    messages = conversation.messages.incoming.where(private: false)
    (message_id ? messages.find_by(id: message_id) : messages.order(:id).last)&.content.to_s.strip
  end

  # (b) the answer to the pending proposal, or (c) the proposal accepted earlier. When the model passes the customer's words, they
  # must be a plain yes; when it passes the exact proposed time, it read the yes itself and the words only must not contradict it.
  def agreed_proposal(conversation, message_id, kind, resolved)
    accepts = ->(start, text) { resolved ? agreed_words?(:fits?, start, text) : agreed_words?(:plain_yes?, start, text) }
    Captain::AppointmentProposal.confirmed_by_text(conversation, message_id, kind: kind.to_s, accepts: accepts) ||
      Captain::AppointmentProposal.accepted(conversation, kind.to_s)
  end

  def proposed_start(proposal, resolved, conversation, given)
    start_at = parse_time(proposal['start'])
    return unless start_at

    given_event = own_event_id(conversation, resolve_event_id(conversation, given[:event_id]) || resolved&.dig(:event_id))
    selection = (given[:selection] || {}).merge(resolved&.dig(:selection) || {})
    return { error: translate('propose_first') } unless proposal_matches?(proposal, start_at, resolved, given_event, selection)

    { start_at: start_at, event_id: proposal['event_id'], selection: selection_metadata(proposal), written: true }
  end

  # The id the model passed counts only when it is one of the customer's own appointments (customer words passed as an id do not).
  def own_event_id(conversation, given)
    given if given.present? && own_appointments(conversation, conversation.contact).any? { |item| item[:id] == given.to_s }
  end

  def proposal_matches?(proposal, start_at, resolved, given_event, selection)
    return false if resolved && resolved[:start_at].to_i != start_at.to_i
    return false if given_event.present? && given_event.to_s != proposal['event_id'].to_s

    Captain::AppointmentSelection::KEYS.all? do |key|
      selection[key].blank? || selection[key].to_s == proposal[key.to_s].to_s
    end
  end

  def agreed_words?(reading, start, text)
    start_at = parse_time(start)
    start_at && Captain::WrittenConfirmation.public_send(reading, text, time: start_at, today: Time.current.in_time_zone(zone).to_date,
                                                                        locale: @assistant.account.locale)
  end

  # The time was agreed but a contact detail is missing: remember it so the customer's next message can be just that detail.
  def remember_accepted(conversation, tool_context, resolved, kind)
    Captain::AppointmentProposal.accept(conversation, resolved, kind: kind.to_s, message_id: tool_context.state[:responding_to_message_id])
  end

  # The new time of a move: only a confirmed call may use the lock's proposal.
  def reschedule_start(conversation, tool_context, value, event_id, confirmed)
    return resolve_start(conversation, value) unless confirmed

    resolve_confirmed_start(conversation, tool_context, value, kind: :reschedule, given: { event_id: event_id })
  end

  # The appointment a move acts on: the one of the proposal, or the id (or button reply) the model passed.
  def reschedule_event(conversation, resolved, event_id)
    ref = resolved[:written] ? resolved[:event_id] : (resolve_event_id(conversation, event_id) || resolved[:event_id])
    own_appointments(conversation, conversation.contact).find { |item| item[:id] == ref.to_s }
  end
end
