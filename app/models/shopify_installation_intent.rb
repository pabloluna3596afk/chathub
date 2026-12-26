class ShopifyInstallationIntent < ApplicationRecord
  belongs_to :account, optional: true
  belongs_to :user, optional: true

  serialize :credentials, coder: JSON
  encrypts :credentials

  def self.issue!(shop:, credentials: nil, account: nil, user: nil)
    nonce = SecureRandom.hex(32)
    create!(nonce_digest: Digest::SHA256.hexdigest(nonce), shop: shop, credentials: credentials,
            account: account, user: user, account_generation: account && Shopify::InstallationGeneration.current(account),
            shop_generation: Shopify::PendingInstallation.generation(shop: shop), expires_at: 10.minutes.from_now)
    Shopify::RetentionJob.set(wait: 10.minutes).perform_later
    nonce
  end

  def self.lookup!(nonce)
    unless nonce.is_a?(String) && nonce.match?(/\A[0-9a-f]{64}\z/)
      raise Shopify::Installation::Invalid.new('Invalid installation nonce', code: :expired)
    end

    find_by!(nonce_digest: Digest::SHA256.hexdigest(nonce))
  end

  def self.invalidate_shop!(shop, before: Time.current)
    where(shop: shop, consumed_at: nil).where(created_at: ..before).find_each do |intent|
      intent.update!(credentials: nil, consumed_at: Time.current)
    end
  end

  def verify!
    if consumed_at.present? || expires_at <= Time.current || shop_generation != Shopify::PendingInstallation.generation(shop: shop)
      raise Shopify::Installation::Invalid.new('Installation authorization expired. Open the app in Shopify again.', code: :expired)
    end
    return unless account && account_generation != Shopify::InstallationGeneration.current(account.reload)

    raise Shopify::Installation::Invalid.new('Installation changed during authorization', code: :expired)
  end

  def consume!(account:, user:, credentials: self.credentials, replace: false)
    Shopify::Installation.with_shop_lock(shop) do
      with_lock do
        account.with_lock do
          verify!
          verify_principal!(account, user)
          bound_credentials = credentials.merge('chathub_admin_user_id' => user.id)
          hook = Shopify::Installation.connect!(account: account, shop: shop, credentials: bound_credentials, replace: replace)
          update!(consumed_at: Time.current, credentials: nil)
          hook
        end
      end
    end
  end

  private

  def verify_principal!(account, user)
    if user_id.present? && user_id != user.id
      raise Shopify::Installation::Invalid.new('Installation belongs to another administrator', code: :other_administrator)
    end
    if account_id.present? && account_id != account.id
      raise Shopify::Installation::Invalid.new('Installation belongs to another account', code: :other_account)
    end
    return if account.account_users.lock.exists?(user_id: user.id, role: :administrator)

    raise Shopify::Installation::Invalid.new('Administrator access is required', code: :admin_required)
  end
end
