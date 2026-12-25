class Shopify::ShopDomain
  FORMAT = /\A[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.myshopify\.(?:com|io)\z/

  def self.normalize(value)
    value.to_s.strip.downcase
  end

  def self.valid?(value)
    normalize(value).match?(FORMAT)
  end

  # Where the app opens inside this store's admin. Built only from a shop the server has already verified.
  def self.app_url(shop, client_id)
    return unless valid?(shop) && client_id.present?

    "https://#{normalize(shop)}/admin/apps/#{ERB::Util.url_encode(client_id)}"
  end
end
