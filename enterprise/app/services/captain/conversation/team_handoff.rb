# Passes a conversation Captain cannot carry on to the team, with a private note. It never writes to the customer.
class Captain::Conversation::TeamHandoff
  REASONS = {
    assistant_disconnected: { category: 'unknown', trigger: 'assignment' },
    customer_unanswered: { category: 'unknown', trigger: 'error' },
    close_blocked: { category: 'policy_restriction', trigger: 'inactivity' },
    delivery_failed: { category: 'unknown', trigger: 'error' },
    plan_without_captain: { category: 'unknown', trigger: 'assignment' }
  }.freeze

  def initialize(conversation, assistant, reason:, note_values: {})
    @conversation = conversation
    @assistant = assistant
    @reason = reason
    @note_values = note_values
  end

  # The block checks the fresh, locked row; a false answer leaves the conversation as it is.
  def perform
    note = conversation.with_lock { transfer if conversation.pending? && conversation.assignee_id.nil? && yield }
    return false unless note

    conversation.dispatch_bot_handoff_event
    dispatch_captain_event
    true
  end

  private

  attr_reader :conversation, :assistant, :reason, :note_values

  def transfer
    routing = Captain::HandoffRouter.new(conversation: conversation, assistant: assistant).plan if serves_inbox?
    conversation.bot_handoff!(dispatch_event: false, routing: routing)
    create_note.tap do |note|
      routing&.append_to(note)
      record_decision(note)
    end
  end

  def serves_inbox?
    assistant && CaptainInbox.exists?(inbox_id: conversation.inbox_id, captain_assistant_id: assistant.id)
  end

  def create_note
    conversation.messages.create!(
      message_type: :outgoing, private: true, sender: assistant, account_id: conversation.account_id, inbox_id: conversation.inbox_id,
      content: I18n.t("captain.notes.handoff_#{reason}", assistant: assistant&.name, locale: conversation.account.locale, **note_values),
      content_attributes: { captain_handoff: { reason_category: REASONS.dig(reason, :category), source: 'safety_net' } }
    )
  end

  def record_decision(note)
    Captain::Decisions::Action.record(
      conversation: conversation, assistant: assistant, decision_key: "handoff:safety_net:#{note.id}", kind: 'handoff',
      origin: 'rule', trigger: REASONS.dig(reason, :trigger), anchor_message: note, reason_code: "#{reason}_handoff", reason_text: note.content
    )
  end

  # The outcome only accepts its own categories; an unclassified handoff is recorded without one.
  def dispatch_captain_event
    category = REASONS.dig(reason, :category)
    Captain::ConversationEvents.handed_off(
      conversation: conversation, assistant: assistant, source: Captain::ConversationEvents::Sources::SAFETY_NET,
      reason_category: (category unless category == 'unknown'), at: Time.current
    )
  end
end
