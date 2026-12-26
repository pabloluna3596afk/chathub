module Enterprise::Conversations::CaptainInvolvement
  private

  # The mark on the conversation is cleared once a person takes it. The outcome keeps the handoffs that sent no reply.
  def sources
    super + [in_scope(ConversationOutcome.where.not(handoff_at: nil)).select('conversation_outcomes.conversation_id')]
  end
end
