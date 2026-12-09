class Shopify::CallbacksController < ApplicationController
  include Shopify::IntegrationHelper

  def show
    verify_oauth_query!
    intent = ShopifyInstallationIntent.lookup!(params[:state])
    raise Shopify::Installation::Invalid, 'OAuth store does not match authorization' unless params[:shop] == intent.shop

    Shopify::Installation.with_shop_lock(intent.shop) do
      intent.verify!
      credentials = Shopify::OfflineToken.exchange_code(oauth_client: oauth_client(intent.shop), code: params[:code], redirect_uri: callback_url)
      intent.consume!(account: intent.account, user: intent.user, credentials: credentials)
    end
    redirect_to "#{ENV.fetch('FRONTEND_URL')}/app/accounts/#{intent.account_id}/settings/integrations/shopify"
  rescue Shopify::Installation::Invalid, Shopify::Installation::Conflict, Shopify::OfflineToken::Error, ActiveRecord::RecordNotFound,
         ActiveRecord::RecordNotUnique
    redirect_to "#{ENV.fetch('FRONTEND_URL')}/app?shopify_error=authorization_failed"
  end

  private

  def oauth_client(shop)
    OAuth2::Client.new(client_id, client_secret, site: "https://#{shop}", token_url: '/admin/oauth/access_token',
                                                 auth_scheme: :request_body, connection_opts: { request: { open_timeout: 5, timeout: 5 } })
  end

  def callback_url
    "#{ENV.fetch('FRONTEND_URL')}/shopify/callback"
  end
end
