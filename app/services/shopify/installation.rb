class Shopify::Installation
  class Error < StandardError
    attr_reader :code

    def initialize(message = nil, code: nil)
      super(message)
      @code = code
    end
  end

  class Conflict < Error; end
  class Invalid < Error; end

  BILLED_MESSAGE = 'This account is billed through its current Shopify store. Disconnect that store from billing first.'.freeze
  SHOP_IN_USE = 'This Shopify store is already connected to another ChatHub account. Disconnect it there first.'.freeze

  def self.with_shop_lock(shop)
    Integrations::Hook.transaction do
      connection = Integrations::Hook.connection
      connection.execute("SELECT pg_advisory_xact_lock(hashtextextended(#{connection.quote(shop)}, 0))")
      yield
    end
  end

  # What connecting `shop` to `account` would do. Raises Conflict when it cannot be done.
  # Returns { hook:, freed:, replaces: } (replaces is the active store that would be replaced).
  def self.plan(account:, shop:)
    hook = account.hooks.find_by(app_id: 'shopify')
    other = Integrations::Hook.where(app_id: 'shopify').where('lower(reference_id) = ?', shop.to_s.downcase)
                              .where.not(account_id: account.id).first
    raise Conflict.new(SHOP_IN_USE, code: :shop_in_use) if other&.enabled?

    replaces = hook.reference_id if hook&.enabled? && hook.reference_id.to_s.downcase != shop.to_s.downcase
    { hook: hook, freed: other, replaces: replaces }
  end

  def self.connect!(account:, shop:, credentials:, replace: false)
    ensure_eligible!(account, credentials)

    account.with_lock do
      plan = self.plan(account: account, shop: shop)
      hook = prepare_hook!(account, plan, shop, replace)
      hook.assign_attributes(installation_attributes(hook, credentials, shop))
      hook.save!
      hook
    end
  end

  def self.prepare_hook!(account, plan, shop, replace)
    if plan[:replaces]
      raise replace_required(plan[:replaces], shop) unless replace
      raise Conflict.new(BILLED_MESSAGE, code: :replace_blocked_billing) if shopify_billed?(account)

      Shopify::UninstallationService.new(hook: plan[:hook]).perform
    end
    free_hook!(plan[:freed])
    hook = account.hooks.find_or_initialize_by(app_id: 'shopify')
    Shopify::Catalog.find_by(hook: hook)&.destroy! if hook.persisted? && hook.reference_id.to_s.downcase != shop.to_s.downcase
    hook
  end

  def self.replace_required(old_shop, shop)
    Conflict.new("This account is connected to #{old_shop}. Connecting #{shop} will replace it.", code: :replace_required)
  end

  def self.free_hook!(hook)
    return unless hook

    Shopify::Catalog.find_by(hook: hook)&.destroy!
    hook.update_columns(reference_id: nil, status: Integrations::Hook.statuses.fetch('disabled')) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.shopify_billed?(account)
    account.respond_to?(:billing_provider) && account.billing_provider == 'shopify'
  end

  def self.installation_attributes(hook, credentials, shop)
    connected_at = Time.current.utc.iso8601(6)
    attributes = Shopify::OfflineToken.installation_attributes(credentials, shop: shop, connected_at: connected_at)
    attributes[:settings][:installation_history] = installation_history(hook, connected_at)
    attributes
  end

  def self.installation_history(hook, ended_at)
    settings = hook.settings || {}
    history = Array(settings['installation_history'])
    return history unless settings['installation_generation'] && settings['connected_at']

    history + [{ 'generation' => settings.fetch('installation_generation'), 'connected_at' => settings.fetch('connected_at'),
                 'ended_at' => ended_at }]
  end

  def self.generation_at(hook, occurred_at)
    settings = hook.settings
    return settings['installation_generation'] if settings['connected_at'].blank? || occurred_at >= Time.iso8601(settings['connected_at'])

    epoch = Array(settings['installation_history']).reverse.find do |item|
      occurred_at.between?(Time.iso8601(item.fetch('connected_at')), Time.iso8601(item.fetch('ended_at')))
    end
    epoch&.fetch('generation')
  end

  def self.ensure_eligible!(account, credentials)
    raise Invalid.new('Encryption must be configured before connecting Shopify', code: :unavailable) unless Chatwoot.encryption_configured?
    raise Invalid.new('Account is suspended', code: :account_suspended) unless account.active?
    raise Invalid.new('Shopify integration is disabled', code: :feature_disabled) unless Shopify::FeatureGate.enabled?(account: account)
    return if (Shopify::IntegrationHelper::REQUIRED_SCOPES - credentials.fetch('scope').split(',')).empty?

    raise Invalid.new('Shopify did not grant the required read scopes', code: :scopes_missing)
  end
end
