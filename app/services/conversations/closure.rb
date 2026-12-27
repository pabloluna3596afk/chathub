class Conversations::Closure
  def self.perform(conversation, attributes: {}, locked: false)
    transition = lambda do
      next if conversation.resolved?

      conversation.assign_attributes(attributes)
      conversation.resolved!
      yield if block_given?
      true
    end
    locked ? transition.call : conversation.with_lock(&transition)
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
