class Shopify::HomeController < ApplicationController
  protect_from_forgery with: :exception, except: [:link, :disconnect]
  before_action :authenticate_shopify!, except: [:show]
  before_action :set_embedded_headers, only: [:show]

  def show
    @notices_enabled = Shopify::HomeHelper::NOTICES_ENABLED
    @pages = helpers.shopify_home_pages
    @page = @pages.include?(params[:page]) ? params[:page] : 'home'
    @home_copy = helpers.shopify_home_copy(:home)
    @embedded_copy = helpers.shopify_home_copy(:embedded)
    @client_id = GlobalConfigService.load('SHOPIFY_CLIENT_ID', nil)
    @support_email = GlobalConfigService.load('MAILER_SUPPORT_EMAIL', nil)
    @frontend_url = ENV.fetch('FRONTEND_URL', request.base_url)
    render template: 'shopify/home/show', layout: false, formats: [:html]
  end

  def status
    hook = Integrations::Hook.find_by(app_id: 'shopify', reference_id: @shop, status: :enabled)
    grant = Shopify::EmbeddedAuthorization.new(shop: @shop, user_id: @shopify_user_id).verify!
    render json: { shop: @shop, connected: true, authorized: true, account: grant.hook.account.slice('id', 'name') }
  rescue Shopify::EmbeddedAuthorization::Denied
    render json: { shop: @shop, connected: hook.present?, authorized: false }
  end

  def disconnect
    grant = Shopify::EmbeddedAuthorization.new(shop: @shop, user_id: @shopify_user_id).verify!
    return head :unprocessable_entity unless params[:confirmed] == true

    Shopify::DisconnectionService.new(hook: grant.hook).perform
    head :no_content
  rescue Shopify::EmbeddedAuthorization::Denied
    head :unauthorized
  end

  def link
    raise Shopify::Installation::Invalid, 'Encryption must be configured before connecting Shopify' unless Chatwoot.encryption_configured?
    raise Shopify::Installation::Invalid, 'Shopify integration is disabled' unless Shopify::FeatureGate.enabled?

    nonce = Shopify::Installation.with_shop_lock(@shop) do
      Shopify::OfflineToken.with_lock(@shop) do
        credentials = Shopify::OfflineToken.exchange_session(shop: @shop, token: @session_token)
        credentials['shopify_user_id'] = @shopify_user_id
        ShopifyInstallationIntent.invalidate_shop!(@shop)
        ShopifyInstallationIntent.issue!(shop: @shop, credentials: credentials)
      end
    end
    fragment = URI.encode_www_form([['shopify_link', nonce], ['shopify_locale', link_locale]].reject { |_, value| value.blank? })
    render json: { link_url: "#{ENV.fetch('FRONTEND_URL', request.base_url)}/app##{fragment}" }
  rescue Shopify::Installation::Invalid, Shopify::Installation::Conflict, Shopify::OfflineToken::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  # The language Shopify showed this page in, so the sign-in screen can speak it. Only a language ChatHub has.
  def link_locale
    value = params[:locale]
    return unless value.is_a?(String) && value.match?(/\A[A-Za-z]{2,3}([_-][A-Za-z]{2,4})?\z/)

    language, region = value.split(/[_-]/)
    available = I18n.available_locales.map(&:to_s)
    [region && "#{language.downcase}_#{region.upcase}", language.downcase].compact.find { |code| available.include?(code) }
  end

  def set_embedded_headers
    shop = Shopify::ShopDomain.normalize(params[:shop])
    ancestors = ['https://admin.shopify.com']
    ancestors << "https://#{shop}" if Shopify::ShopDomain.valid?(shop)
    response.headers['Content-Security-Policy'] = "frame-ancestors #{ancestors.join(' ')};"
    response.headers.delete('X-Frame-Options')
    response.headers['Cache-Control'] = 'no-store'
  end

  def authenticate_shopify!
    @session_token = request.authorization&.delete_prefix('Bearer ')
    payload = Shopify::SessionToken.verify_payload!(@session_token)
    @shop = URI.parse(payload.fetch('dest')).host
    @shopify_user_id = payload.fetch('sub')
    response.headers['Cache-Control'] = 'no-store'
  rescue Shopify::SessionToken::Invalid
    response.headers['X-Shopify-Retry-Invalid-Session-Request'] = '1'
    head :unauthorized
  end
end
