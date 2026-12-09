class Shopify::UninstallationService
  def initialize(hook:, occurred_at: nil, delete_hook: false)
    @hook = hook
    @account = hook.account
    @occurred_at = occurred_at
    @delete_hook = delete_hook
  end

  def perform
    Shopify::Installation.with_shop_lock(hook.reference_id) { perform_uninstall }
  end

  private

  def perform_uninstall
    failure = nil
    outcome = :stale
    account.with_lock do
      hook.with_lock do
        next if stale_event?

        begin
          Shopify::InstallationGeneration.advance!(account)
          ShopifyInstallationIntent.invalidate_shop!(hook.reference_id)
          Shopify::PendingInstallation.invalidate_shop!(shop: hook.reference_id)
          Rails.cache.delete("shopify:subscription_snapshot:account:#{account.id}")
          uninstall
          outcome = :uninstalled
        rescue StandardError => e
          failure = e
        end
      end
    end
    raise failure if failure

    outcome
  end

  attr_reader :account, :hook, :occurred_at, :delete_hook

  def stale_event?
    connected_at = hook.settings['connected_at']
    return false if occurred_at.blank? || connected_at.blank?

    occurred_at < Time.iso8601(connected_at)
  end

  def uninstall
    hook.update!(status: :disabled, access_token: nil, shopify_refresh_token: nil, shopify_token_metadata: {},
                 settings: hook.settings.except('scope'))
  end
end

Shopify::UninstallationService.prepend_mod_with('Shopify::UninstallationService')
