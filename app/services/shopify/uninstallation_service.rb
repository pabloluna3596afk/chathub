class Shopify::UninstallationService < Shopify::DisconnectionService
  private

  def success_result
    :uninstalled
  end
end

Shopify::UninstallationService.prepend_mod_with('Shopify::UninstallationService')
