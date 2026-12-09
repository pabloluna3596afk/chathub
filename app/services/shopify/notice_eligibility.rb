class Shopify::NoticeEligibility
  def initialize(delivery, setting, consent)
    @delivery = delivery
    @setting = setting
    @consent = consent
  end

  def reason
    installation_reason || scheduling_reason || consent_reason || contact_reason || template_reason
  end

  private

  def installation_reason
    hook = @delivery.hook
    return 'inactive_installation' unless hook.enabled?
    return 'inactive_installation' unless hook.settings.fetch('installation_generation') == @delivery.generation
    return 'inactive_installation' unless Shopify::FeatureGate.enabled?(account: hook.account)
    return 'missing_scopes' unless required_scopes?

    nil
  end

  def scheduling_reason
    return 'expired' if @delivery.occurred_at < 24.hours.ago
    return 'disabled' unless @setting && (@setting.enabled? || @delivery.test?)

    nil
  end

  def required_scopes?
    scopes = @delivery.hook.settings.fetch('scope').split(',')
    (Shopify::IntegrationHelper::REQUIRED_SCOPES - scopes).empty?
  end

  def consent_reason
    return 'no_consent' unless @consent&.granted?
    return 'no_consent' if @consent.redacted?
    return 'no_consent' unless @consent.generation == @delivery.generation

    nil
  end

  def contact_reason
    contact = @consent.contact
    return 'missing_contact' unless contact&.account_id == @delivery.hook.account_id
    return 'invalid_phone' unless contact.phone_number&.match?(/\A\+[1-9]\d{6,14}\z/)
    return 'no_consent' unless JSON.parse(@consent.evidence).fetch('phone_number') == contact.phone_number

    nil
  end

  def template_reason
    'template_unavailable' unless @setting.template(@delivery.event)
  end
end
