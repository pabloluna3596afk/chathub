class Captain::Tools::ResolveConversationTool < Captain::Tools::BasePublicTool
  description 'Resolve a conversation when the issue has been addressed or the conversation should be closed'
  parameter :reason, type: 'string', description: 'Brief reason for resolving the conversation', required: true

  def perform(tool_context, reason:)
    conversation = find_conversation(tool_context.state)
    return failure_result('Conversation not found', tool_context.state) unless conversation
    return failure_result("Conversation ##{conversation.display_id} is already resolved", tool_context.state) if conversation.resolved?
    return failure_result('Auto-resolve is disabled for this assistant', tool_context.state) if @assistant.inactive_conversation_resolution_disabled?

    log_resolution(conversation, reason)

    decision_key = "resolve:tool:#{conversation.id}:#{conversation.messages.maximum(:id)}"
    closed = conversation.with_captain_activity_context(reason: reason, reason_type: :tool, decision_key: decision_key) do
      Captain::Conversation::ResolutionTransition.close(conversation, @assistant) do
        Captain::Conversation::ResolutionMessageService.new(conversation: conversation, assistant: @assistant).perform
        Captain::Decisions::Action.record(
          conversation: conversation, assistant: @assistant, kind: 'resolve', origin: 'tool', trigger: 'tool',
          reason_code: 'tool_resolve', reason_text: reason, decision_key: decision_key, evidence: { action: 'resolve' }
        )
      end
    end
    return failure_result('The conversation could not be resolved. Check its status and required data.', tool_context.state) unless closed

    dispatch_committed_resolution(conversation)

    "Conversation ##{conversation.display_id} resolved#{" (Reason: #{reason})" if reason}"
  end

  private

  def log_resolution(conversation, reason)
    log_tool_usage('resolve_conversation', { conversation_id: conversation.id, reason_length: reason.to_s.length })
  end

  def dispatch_committed_resolution(conversation)
    ActiveRecord.after_all_transactions_commit do
      Captain::ConversationEvents.resolved(conversation: conversation, assistant: @assistant,
                                           source: Captain::ConversationEvents::Sources::TOOL, at: Time.current)
    end
  end

  def permissions
    %w[conversation_manage conversation_unassigned_manage conversation_participating_manage]
  end
end
