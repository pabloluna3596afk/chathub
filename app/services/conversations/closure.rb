class Conversations::Closure
  def self.perform(conversation)
    conversation.with_lock do
      next if conversation.resolved?

      previous_status = conversation.status
      conversation.status = :resolved
      conversation.validate!
      conversation.status = previous_status
      yield if block_given?
      # Save status last so state writes in the block cannot erase status-change callbacks.
      conversation.status = :resolved
      conversation.save!(validate: false)
      true
    end
  rescue ActiveRecord::RecordInvalid => e
    raise unless e.record == conversation && record_blocked(conversation)

    false
  end

  def self.record_blocked(conversation)
    errors = conversation.errors[:status].dup
    return false if errors.empty?

    conversation.restore_attributes
    Rails.logger.info("[Closure] blocked conversation=#{conversation.id} reasons=#{errors.join(',')}")
    Conversations::SystemAuditNote.perform(
      conversation: conversation,
      content: I18n.t('business_rules.closure_blocked', locale: conversation.account.locale),
      content_attributes: { closure_blocked: errors }
    )
    true
  end
end
