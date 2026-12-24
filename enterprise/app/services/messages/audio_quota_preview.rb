class Messages::AudioQuotaPreview < ActiveSupport::CurrentAttributes
  attribute :account_previews, :account_balances

  def self.for(attachment)
    return availability_for(attachment) unless Rails.application.executor.active?

    self.account_previews ||= {}
    account_previews[attachment.account_id] ||= availability_for(attachment)
  end

  # For agents only: the remaining balance must not reach contacts or webhooks.
  def self.with_balance(attachment, units:)
    preview = self.for(attachment).merge(units: units)
    return preview unless preview[:available]

    remaining = balance_for(attachment)
    return preview if remaining >= units

    preview.merge(available: false, remaining: remaining, reason: remaining.positive? ? 'quota_insufficient' : 'quota_exhausted')
  end

  def self.balance_for(attachment)
    return attachment.message.account.internal_ai_units_available unless Rails.application.executor.active?

    self.account_balances ||= {}
    account_balances[attachment.account_id] ||= attachment.message.account.internal_ai_units_available
  end
  private_class_method :balance_for

  def self.availability_for(attachment)
    Messages::AudioTranscriptionService.new(attachment).quota_preview.except(:units)
  end
  private_class_method :availability_for
end
