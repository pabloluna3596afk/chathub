class Shopify::HomeController < ActionController::API
  before_action :authenticate_shopify!, except: [:show]

  def show
    @client_id = GlobalConfigService.load('SHOPIFY_CLIENT_ID', nil)
    response.headers['Content-Security-Policy'] = "frame-ancestors https://*.myshopify.com https://admin.shopify.com;"
    response.headers.delete('X-Frame-Options')
    response.headers['Cache-Control'] = 'no-store'
    render template: 'shopify/home/show', layout: false, formats: [:html]
  end

  def status
    hook = Integrations::Hook.find_by(app_id: 'shopify', reference_id: @shop, status: :enabled)
    render json: { shop: @shop, connected: hook.present? }
  end

  def link
    raise Shopify::Installation::Invalid, 'Encryption must be configured before connecting Shopify' unless Chatwoot.encryption_configured?
    raise Shopify::Installation::Invalid, 'Shopify integration is disabled' unless Shopify::FeatureGate.enabled?

    nonce = Shopify::Installation.with_shop_lock(@shop) do
      Shopify::OfflineToken.with_lock(@shop) do
        if Integrations::Hook.exists?(app_id: 'shopify', reference_id: @shop, status: :enabled)
          raise Shopify::Installation::Conflict, 'This Shopify store is already connected'
        end
        credentials = Shopify::OfflineToken.exchange_session(shop: @shop, token: @session_token)
        ShopifyInstallationIntent.where(shop: @shop, consumed_at: nil).update_all(credentials: nil, consumed_at: Time.current)
        ShopifyInstallationIntent.issue!(shop: @shop, credentials: credentials)
      end
    end
    render json: { link_url: "#{ENV.fetch('FRONTEND_URL')}/app#shopify_link=#{nonce}" }
  rescue Shopify::Installation::Invalid, Shopify::Installation::Conflict, Shopify::OfflineToken::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def authenticate_shopify!
    @session_token = request.authorization&.delete_prefix('Bearer ')
    @shop = Shopify::SessionToken.verify!(@session_token)
    response.headers['Cache-Control'] = 'no-store'
  rescue Shopify::SessionToken::Invalid
    response.headers['X-Shopify-Retry-Invalid-Session-Request'] = '1'
    head :unauthorized
  end
end
