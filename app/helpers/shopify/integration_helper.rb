module Shopify::IntegrationHelper
  REQUIRED_SCOPES = %w[read_customers read_orders read_fulfillments].freeze
  CATALOG_SCOPES = %w[read_products read_inventory].freeze
  OAUTH_SCOPES = (REQUIRED_SCOPES + CATALOG_SCOPES).freeze

  private

  def client_id
    @client_id ||= GlobalConfigService.load('SHOPIFY_CLIENT_ID', nil)
  end

  def client_secret
    @client_secret ||= GlobalConfigService.load('SHOPIFY_CLIENT_SECRET', nil)
  end

  def verify_oauth_query!
    values = request.query_parameters.symbolize_keys.slice(:code, :shop, :timestamp, :state, :host, :hmac)
    raise Shopify::Installation::Invalid, 'Invalid Shopify OAuth callback parameters' unless values.length == 6 && values.values.all?(String)

    Shopify::ApiContext.setup!
    query = ShopifyAPI::Auth::Oauth::AuthQuery.new(**values)
    valid_time = params[:timestamp].match?(/\A\d+\z/) && (Time.current.to_i - params[:timestamp].to_i).abs <= 10.minutes.to_i
    raise Shopify::Installation::Invalid, 'Invalid Shopify OAuth signature' unless valid_time && ShopifyAPI::Utils::HmacValidator.validate(query)
  end
end
