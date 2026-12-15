class Shopify::UninstallationService < Shopify::DisconnectionService
  private

  def success_result
    :uninstalled
  end

  def uninstall
    Shopify::Catalog.find_by(hook: hook)&.destroy!
    super
  end
end

Shopify::UninstallationService.prepend_mod_with('Shopify::UninstallationService')
