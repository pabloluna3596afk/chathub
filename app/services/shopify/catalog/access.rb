class Shopify::Catalog::Access
  def initialize(account:)
    @account = account
  end

  def allowed?
    @account.active? && @account.feature_enabled?('captain_integration') && Shopify::FeatureGate.enabled?(account: @account)
  end

  def hook
    @hook ||= @account.hooks.find_by(app_id: 'shopify')
  end

  def connected?
    (hook&.enabled? && hook.access_token.present? && hook.settings['custom_app_id'].blank?) || false
  end

  def reconnect_required?
    return false unless hook&.enabled?

    scopes = hook.settings.fetch('scope', '').split(',')
    !connected? || (Shopify::IntegrationHelper::OAUTH_SCOPES - scopes).any? || hook.settings['installation_generation'].blank?
  end

  def eligible?
    allowed? && connected? && !reconnect_required?
  end

  def catalog
    record = Shopify::Catalog.find_by(hook_id: hook.id) if hook
    record if record&.current_installation?(hook)
  end
end
