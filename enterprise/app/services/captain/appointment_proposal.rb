# The one time (or change) Captain last asked a customer to confirm, remembered per conversation. It lets a typed yes
# ("Sí", "dale", "Sí, confirmo el jueves") stand for the proposal the same way the tap of its button does.
#
# A typed yes only counts when it is unambiguous: the proposal is the last one made and nothing else was said since,
# the customer's messages right after Captain's proposal contain a plain yes and no other time (Captain::WrittenConfirmation),
# and it is the same customer and the same kind of action. The tools still check the slot, the contact, the service and the
# booking window again, exactly as for a tapped button.
class Captain::AppointmentProposal
  TTL = Captain::QuickReplies::CHOICES_TTL
  KINDS = %w[book reschedule].freeze

  class << self
    # choice: what the confirmation button stands for ('start', 'contact_id', 'event_id', service/person/place ids).
    def record(conversation, choice, value:, responding_to:)
      return if responding_to.blank?

      kind = choice['event_id'].present? ? 'reschedule' : 'book'
      payload = choice.merge('kind' => kind, 'value' => value, 'responding_to' => responding_to)
      Redis::Alfred.setex(key(conversation), payload.to_json, TTL)
    end

    # The customer said yes to this time but a contact detail is missing (the tool asked for it). The next message can be just that
    # detail, so the time stays agreed until it is booked, the proposal changes or the customer turns it down.
    # resolved: { start_at:, event_id:, selection: }.
    def accept(conversation, resolved, kind:, message_id:)
      payload = { 'kind' => kind, 'start' => resolved[:start_at].iso8601, 'contact_id' => conversation.contact_id, 'accepted' => true,
                  'accepted_after' => message_id || conversation.messages.incoming.maximum(:id).to_i, 'event_id' => resolved[:event_id] }
      payload.merge!((resolved[:selection] || {}).transform_keys(&:to_s))
      Redis::Alfred.setex(key(conversation), payload.compact.to_json, TTL)
    end

    # The accepted proposal of this kind, unless the customer has written something that turns it down since.
    def accepted(conversation, kind)
      proposal = stored(conversation)
      return unless proposal && proposal['accepted'] && proposal['kind'] == kind && same_customer?(conversation, proposal)

      later = conversation.messages.incoming.where(private: false).where('id > ?', proposal['accepted_after'].to_i)
      proposal unless later.any? { |message| Captain::WrittenConfirmation.turns_down?(message.content) }
    end

    def clear(conversation)
      Redis::Alfred.delete(key(conversation))
    end

    # The pending proposal when the customer's message `message_id` is the immediate answer to it: Captain's proposal
    # message is the only message since the proposal turn, and the customer wrote only after it. [proposal, customer text] or nil.
    def awaiting_answer(conversation, message_id)
      proposal = stored(conversation)
      return unless proposal && !proposal['accepted'] && same_customer?(conversation, proposal)

      thread = answer_thread(conversation, proposal, message_id)
      return unless thread

      [proposal, thread.drop(1).filter_map { |message| message.content.presence }.join(' ')]
    end

    # Same as awaiting_answer, and the text is a plain yes to exactly this proposal. `kind` is 'book' or 'reschedule'.
    def confirmed_by_text(conversation, message_id, kind:, accepts:)
      proposal, text = awaiting_answer(conversation, message_id)
      proposal if proposal && proposal['kind'] == kind && text.present? && accepts.call(proposal['start'], text)
    end

    # What the model is told each turn while the customer's message answers a pending proposal: the exact time, the kind
    # and who it is for, so a typed yes can be passed on as it is. Brief; nil when nothing is pending.
    def prompt_context(conversation, message_id, account)
      proposal, = awaiting_answer(conversation, message_id)
      return unless proposal

      zone = Integrations::GoogleCalendar::Timezone.for(account)
      start_at = Integrations::GoogleCalendar::Timezone.parse(proposal['start'].to_s, zone: zone)
      { 'kind' => proposal['kind'], 'start' => proposal['start'], 'event_id' => proposal['event_id'],
        'when' => Captain::AppointmentFormat.long(start_at, locale: account.locale, zone: zone),
        'subject' => subject_of(account, proposal) }.compact
    rescue ArgumentError
      nil
    end

    private

    def subject_of(account, proposal)
      selection = Captain::AppointmentSelection.new(account, proposal.slice(*Captain::AppointmentSelection::KEYS.map(&:to_s)))
      return unless selection.service

      [selection.service_label, selection.person_label].compact_blank.map(&:to_s).join(' · ')
    end

    def answer_thread(conversation, proposal, message_id)
      thread = thread_since(conversation, proposal['responding_to'], message_id || conversation.messages.incoming.maximum(:id))
      thread if thread && proposal_message?(conversation, proposal, thread.first)
    end

    def same_customer?(conversation, proposal) = proposal['contact_id'] == conversation.contact_id

    def stored(conversation)
      raw = Redis::Alfred.get(key(conversation))
      found = raw.present? ? JSON.parse(raw) : nil
      found if found && KINDS.include?(found['kind'])
    end

    # Public messages after the proposal turn's customer message, up to the answer: Captain's one reply first, the customer's after.
    def thread_since(conversation, proposal_message_id, message_id)
      list = conversation.messages.where(private: false, message_type: [:incoming, :outgoing])
                         .where(id: (proposal_message_id + 1)..message_id).order(:id).to_a
      return unless list.size >= 2 && list.last.incoming?
      return unless list.first.outgoing? && list.first.sender_type == 'Captain::Assistant'
      return if list.drop(1).any?(&:outgoing?)

      list
    end

    # With buttons, the proposal message must be the one that carries them (a reply to something else does not).
    def proposal_message?(conversation, proposal, message)
      return true unless Captain::QuickReplies.supported?(conversation.inbox)

      items = message.content_attributes.to_h['items']
      message.input_select? && Array(items).any? { |item| item['value'] == proposal['value'] }
    end

    def key(conversation)
      format(Redis::RedisKeys::CAPTAIN_APPOINTMENT_PROPOSAL, conversation_id: conversation.id)
    end
  end
end
