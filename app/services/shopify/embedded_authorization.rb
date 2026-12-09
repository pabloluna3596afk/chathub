class Shopify::EmbeddedAuthorization
  class Denied < StandardError; end
  attr_reader :hook, :account_user

  def initialize(shop:, user_id:)
    @shop = shop
    @user_id = user_id
  end

  def verify!
    @hook = Integrations::Hook.find_by(app_id: 'shopify', reference_id: @shop, status: :enabled)
    raise Denied unless hook && hook.shopify_token_metadata['shopify_user_id'] == @user_id

    account = hook.account
    @account_user = account.account_users.find_by(user_id: hook.shopify_token_metadata['chathub_admin_user_id'], role: :administrator)
    raise Denied unless account_user && account.active? && account_user.user.active_for_authentication?
    raise Denied unless Shopify::FeatureGate.enabled?(account: account)

    self
  end
end
