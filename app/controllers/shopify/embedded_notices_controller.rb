class Shopify::EmbeddedNoticesController < Api::V1::Accounts::Integrations::ShopifyNoticesController
  private

  def authenticate_by_access_token?
    false
  end

  def authenticate_user!
    payload = Shopify::SessionToken.verify_payload!(request.authorization&.delete_prefix('Bearer '))
    shop = URI.parse(payload.fetch('dest')).host
    @embedded = Shopify::EmbeddedAuthorization.new(shop: shop, user_id: payload.fetch('sub')).verify!
    Current.user = @embedded.account_user.user
    response.headers['Cache-Control'] = 'no-store'
  rescue Shopify::SessionToken::Invalid, Shopify::EmbeddedAuthorization::Denied
    render json: { error: I18n.t('shopify.home.admin_required') }, status: :unauthorized
  end

  def current_account
    Current.account = @embedded.hook.account
    Current.account_user = @embedded.account_user
  end

  def current_user
    @embedded&.account_user&.user
  end
end
