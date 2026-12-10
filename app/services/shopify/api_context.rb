class Shopify::ApiContext
  API_VERSION = '2026-10'.freeze
  class ConfigurationError < StandardError; end

  def self.admin_client(hook:)
    setup!
    token = Shopify::OfflineToken.new(hook: hook).access_token
    session = ShopifyAPI::Auth::Session.new(shop: hook.reference_id, access_token: token)
    ShopifyAPI::Clients::Graphql::Admin.new(session: session, api_version: API_VERSION)
  end

  def self.setup!
    api_key = GlobalConfigService.load('SHOPIFY_CLIENT_ID', nil).to_s
    api_secret_key = GlobalConfigService.load('SHOPIFY_CLIENT_SECRET', nil).to_s
    raise ConfigurationError, 'Shopify API credentials are unavailable' if api_key.blank? || api_secret_key.blank?

    ShopifyAPI::Context.setup(
      api_key: api_key,
      api_secret_key: api_secret_key,
      api_version: API_VERSION,
      scope: Shopify::IntegrationHelper::REQUIRED_SCOPES.join(','),
      is_embedded: true,
      is_private: false
    )
  end
end
