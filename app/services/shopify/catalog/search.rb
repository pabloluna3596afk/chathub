class Shopify::Catalog::Search
  CACHE_TTL = 60.seconds
  MAX_QUERY_LENGTH = 200

  def initialize(access:, source:)
    @access = access
    @source = source
  end

  def perform(query:)
    raise ArgumentError, 'invalid_query' unless query.is_a?(String) && query.strip.present? && query.length <= MAX_QUERY_LENGTH

    result = { products: [], source: @source, cached: false, updated_at: nil, reconnect_required: @access.reconnect_required? }
    return result unless @access.eligible?

    @source == 'synced' ? synced(query.strip, result) : live(query.strip, result)
  end

  private

  def synced(query, result)
    catalog = @access.catalog
    return result unless catalog&.snapshot

    term = query.sub(/\?.*\z/, '') if query.match?(%r{\Ahttps?://}i)
    products = catalog.products.where(snapshot: catalog.snapshot).matching(term || query).order(:shopify_id)
                      .limit(Shopify::Catalog::ProductSerializer::PRODUCT_LIMIT).pluck(:payload)
    result.merge(products: Shopify::Catalog::ProductSerializer.compact(products, query: query), updated_at: catalog.last_synced_at&.iso8601)
  end

  def live(query, result)
    hook = @access.hook
    key = ['shopify_catalog', hook.account_id, hook.id, hook.settings.fetch('installation_generation'), hook.reference_id,
           Digest::SHA256.hexdigest(query.downcase)].join(':')
    cached = Rails.cache.read(key)
    return result.merge(cached).merge(cached: true) if cached

    page = Shopify::Catalog::Client.new(hook: hook).page(query: query)
    data = { products: Shopify::Catalog::ProductSerializer.compact(page.fetch(:products), query: query), updated_at: Time.current.iso8601 }
    Rails.cache.write(key, data, expires_in: CACHE_TTL)
    result.merge(data)
  end
end
