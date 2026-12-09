class Shopify::Installation
  class Conflict < StandardError; end
  class Invalid < StandardError; end

  def self.with_shop_lock(shop)
    Integrations::Hook.transaction do
      connection = Integrations::Hook.connection
      connection.execute("SELECT pg_advisory_xact_lock(hashtextextended(#{connection.quote(shop)}, 0))")
      yield
    end
  end

  def self.connect!(account:, shop:, credentials:)
    ensure_eligible!(account, credentials)

    account.with_lock do
      hook = account.hooks.find_or_initialize_by(app_id: 'shopify')
      raise Conflict, 'This account is already linked to a different Shopify store' if hook.persisted? && hook.reference_id != shop
      raise Conflict, 'This Shopify store is already linked to another account' if Integrations::Hook.where(app_id: 'shopify', reference_id: shop)
                                                                                                     .where.not(account_id: account.id).exists?

      hook.assign_attributes(Shopify::OfflineToken.installation_attributes(credentials, shop: shop, connected_at: Time.current.utc.iso8601(6)))
      hook.save!
      hook
    end
  end

  def self.ensure_eligible!(account, credentials)
    raise Invalid, 'Encryption must be configured before connecting Shopify' unless Chatwoot.encryption_configured?
    raise Invalid, 'Account is suspended' unless account.active?
    raise Invalid, 'Shopify integration is disabled' unless Shopify::FeatureGate.enabled?(account: account)
    return if (Shopify::IntegrationHelper::REQUIRED_SCOPES - credentials.fetch('scope').split(',')).empty?

    raise Invalid, 'Shopify did not grant the required read scopes'
  end
end
