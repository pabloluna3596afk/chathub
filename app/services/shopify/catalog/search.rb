class Shopify::Catalog::Search
  CACHE_TTL = 60.seconds
  MAX_QUERY_LENGTH = 200
  MAX_SYNCED_CANDIDATES = 100

  def initialize(access:, source:)
    @access = access
    @source = source
  end

  def perform(query:)
    raise ArgumentError, 'invalid_query' unless query.is_a?(String) && query.strip.present? && query.length <= MAX_QUERY_LENGTH

    result = { products: [], source: @source, cached: false, updated_at: nil, reconnect_required: @access.reconnect_required?,
               products_truncated: false, incomplete: true, incomplete_reason: 'unavailable' }
    return result unless @access.eligible?

    @source == 'synced' ? synced(query.strip, result) : live(query.strip, result)
  end

  private

  def synced(query, result)
    catalog = @access.catalog
    return result.merge(incomplete_reason: 'not_synced') unless catalog&.snapshot

    term = query.sub(/\?.*\z/, '') if query.match?(%r{\Ahttps?://}i)
    products = catalog.products.where(snapshot: catalog.snapshot).matching(term || query).order(:shopify_id)
                      .limit(MAX_SYNCED_CANDIDATES + 1).pluck(:payload)
    incomplete = products.size > MAX_SYNCED_CANDIDATES
    data = Shopify::Catalog::ProductSerializer.search_result(products.first(MAX_SYNCED_CANDIDATES), query: query)
    reason = incomplete ? 'candidate_budget' : data[:incomplete_reason]
    result.merge(data).merge(updated_at: catalog.last_synced_at&.iso8601, incomplete: reason.present?, incomplete_reason: reason)
  end

  def live(query, result)
    hook = @access.hook
    key = ['shopify_catalog', hook.account_id, hook.id, hook.settings.fetch('installation_generation'), hook.reference_id,
           Digest::SHA256.hexdigest(query.downcase)].join(':')
    cached = Rails.cache.read(key)
    return result.merge(cached).merge(cached: true) if cached

    data = Shopify::Catalog::LiveSearch.new(hook: hook).perform(query: query).merge(updated_at: Time.current.iso8601)
    Rails.cache.write(key, data, expires_in: CACHE_TTL)
    result.merge(data)
  end
end
