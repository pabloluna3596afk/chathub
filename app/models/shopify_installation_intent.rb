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
    raise Shopify::Installation::Invalid, 'Invalid installation nonce' unless nonce.is_a?(String) && nonce.match?(/\A[0-9a-f]{64}\z/)

    find_by!(nonce_digest: Digest::SHA256.hexdigest(nonce))
  end

  def self.invalidate_shop!(shop, before: Time.current)
    where(shop: shop, consumed_at: nil).where(created_at: ..before).find_each do |intent|
      intent.update!(credentials: nil, consumed_at: Time.current)
    end
  end

  def verify!
    if consumed_at.present? || expires_at <= Time.current || shop_generation != Shopify::PendingInstallation.generation(shop: shop)
      raise Shopify::Installation::Invalid, 'Installation authorization expired. Open the app in Shopify again.'
    end
    return unless account && account_generation != Shopify::InstallationGeneration.current(account.reload)

    raise Shopify::Installation::Invalid, 'Installation changed during authorization'
  end

  def consume!(account:, user:, credentials: self.credentials)
    Shopify::Installation.with_shop_lock(shop) do
      with_lock do
        verify!
        raise Shopify::Installation::Invalid, 'Installation belongs to another administrator' if user_id.present? && user_id != user.id
        raise Shopify::Installation::Invalid, 'Installation belongs to another account' if account_id.present? && account_id != account.id

        account.with_lock do
          unless account.account_users.lock.exists?(user_id: user.id, role: :administrator)
            raise Shopify::Installation::Invalid, 'Administrator access is required'
          end

          verify!
          hook = Shopify::Installation.connect!(account: account, shop: shop, credentials: credentials)
          update!(consumed_at: Time.current, credentials: nil)
          hook
        end
      end
    end
  end
end
