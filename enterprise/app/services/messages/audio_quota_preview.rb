class Messages::AudioQuotaPreview < ActiveSupport::CurrentAttributes
  attribute :account_previews

  def self.for(attachment)
    return availability_for(attachment) unless Rails.application.executor.active?

    self.account_previews ||= {}
    account_previews[attachment.account_id] ||= availability_for(attachment)
  end

  def self.availability_for(attachment)
    Messages::AudioTranscriptionService.new(attachment).quota_preview.except(:units)
  end
  private_class_method :availability_for
end
