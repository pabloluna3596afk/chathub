class Messages::AudioQuotaPreview < ActiveSupport::CurrentAttributes
  # Automatic transcription stops at this share of the monthly bag, so the button still has actions left.
  LOW_BALANCE_RATIO = 0.1

  attribute :account_previews, :account_balances

  def self.for(attachment)
    availability_of(attachment).merge(units: Messages::AudioTranscriptionService.new(attachment).quota_units)
  end

  # For agents only: the remaining balance must not reach contacts or webhooks.
  def self.with_balance(attachment)
    preview = self.for(attachment)
    return preview unless preview[:available]

    remaining = balance_for(attachment)[:current_available]
    return preview if remaining >= preview[:units]

    preview.merge(available: false, remaining: remaining, reason: remaining.positive? ? 'quota_insufficient' : 'quota_exhausted')
  end

  def self.low_balance?(attachment)
    balance = balance_for(attachment)
    balance[:total_count].present? && balance[:current_available] <= balance[:total_count] * LOW_BALANCE_RATIO
  end

  def self.availability_of(attachment)
    return availability_for(attachment) unless Rails.application.executor.active?

    self.account_previews ||= {}
    account_previews[attachment.account_id] ||= availability_for(attachment)
  end
  private_class_method :availability_of

  def self.balance_for(attachment)
    return attachment.message.account.internal_ai_limits unless Rails.application.executor.active?

    self.account_balances ||= {}
    account_balances[attachment.account_id] ||= attachment.message.account.internal_ai_limits
  end
  private_class_method :balance_for

  def self.availability_for(attachment)
    Messages::AudioTranscriptionService.new(attachment).availability
  end
  private_class_method :availability_for
end
