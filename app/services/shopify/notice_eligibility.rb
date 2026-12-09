class Shopify::NoticeEligibility
  def initialize(delivery, setting, consent)
    @delivery = delivery
    @setting = setting
    @consent = consent
  end

  def reason
    hook = @delivery.hook
    return 'inactive_installation' unless hook.enabled? && hook.settings.fetch('installation_generation') == @delivery.generation
    return 'expired' if @delivery.occurred_at < 24.hours.ago
    return 'disabled' unless @setting&.enabled?
    return 'no_consent' unless @consent&.granted? && !@consent.redacted? && @consent.generation == @delivery.generation
    return 'missing_contact' unless @consent.contact&.account_id == hook.account_id
    return 'invalid_phone' unless @consent.contact.phone_number&.match?(/\A\+[1-9]\d{6,14}\z/)
    return 'no_consent' unless JSON.parse(@consent.evidence).fetch('phone_number') == @consent.contact.phone_number
    return 'template_unavailable' unless @setting.template(@delivery.event)

    nil
  end
end
