module Enterprise::MessageTemplates::HookExecutionService
  def trigger_templates
    super
    return unless captain_conversation_message?

    # Eligibility is demand-level: every inbound customer message in a
    # Captain-connected inbox counts, including conversations a human grabbed
    # first or that arrive while the account is over its usage limit —
    # otherwise the coverage denominator only ever contains conversations
    # Captain was already about to answer.
    track_captain_eligibility
    return if conversation.assignee_id.present?

    return captain_plan_lost unless conversation.account.feature_enabled?('captain_integration')
    return captain_unavailable unless inbox.captain_active?
    # Captain only answers the conversations assigned to it: any other reply would be generated and then discarded.
    return unless Captain::Conversation::TurnAuthority.owned?(conversation, inbox.captain_assistant)
    return if message.id <= conversation.additional_attributes.fetch('captain_assignment_message_id', 0)

    Captain::Conversation::ResponseSchedulerService.new(message: message).perform
  end

  def should_send_greeting?
    return false if captain_handling_conversation?

    super
  end

  def should_send_out_of_office_message?
    return false if captain_handling_conversation?

    super
  end

  def should_send_email_collect?
    return false if captain_handling_conversation?

    super
  end

  private

  def track_captain_eligibility
    return unless conversation.account.feature_enabled?('captain_integration_v2')

    Captain::ConversationOutcomeTracker.new(
      conversation: conversation,
      assistant: inbox.captain_assistant
    ).record_eligibility(at: message.created_at)
  end

  def captain_conversation_message?
    message.captain_response_triggering? && captain_assistant_configured? && !inbox.external_bot_active?
  end

  # Captain is paused (no AI key, or no responses left). A pending conversation is handed off; one
  # that was never taken gets a single note on its first customer message so agents know why.
  def captain_unavailable
    return perform_handoff if conversation.pending?

    create_unavailable_note if first_customer_message?
  end

  # The plan no longer includes Captain: a conversation it was answering would stay pending and mute.
  def captain_plan_lost
    Captain::Conversation::PlanLossHandoffJob.hand_off(conversation) if conversation.pending?
  end

  def first_customer_message?
    conversation.messages.incoming.where(private: false).count == 1
  end

  def create_unavailable_note
    Captain::Conversation::UsageLimitHandoff.new(conversation: conversation).create_unavailable_note
  end

  def perform_handoff
    Captain::Conversation::UsageLimitHandoff.new(conversation: conversation).perform
  end

  def captain_handling_conversation?
    conversation.pending? && conversation.assignee_id.blank? && captain_assistant_configured?
  end

  def captain_assistant_configured?
    inbox.captain_assistant.present?
  end
end
