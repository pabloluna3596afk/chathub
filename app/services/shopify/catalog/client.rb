class Shopify::Catalog::Client
  class Error < StandardError; end
  class Throttled < Error; end

  PAGE_SIZE = 25
  QUERY = <<~GRAPHQL.freeze
    query CaptainCatalog($query: String!, $after: String) {
      shop { currencyCode }
      productVariants(first: #{PAGE_SIZE}, after: $after, query: $query, sortKey: ID) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id title sku price compareAtPrice availableForSale inventoryQuantity
          selectedOptions { name value }
          product {
            id title description(truncateAt: 240) status onlineStoreUrl productType tags
            featuredImage { url }
            collections(first: 10) { nodes { id title } }
          }
        }
      }
    }
  GRAPHQL
  HANDLE_QUERY = <<~GRAPHQL.freeze
    query CatalogHandle($query: String!) {
      products(first: 1, query: $query) { nodes { legacyResourceId } }
    }
  GRAPHQL

  def initialize(hook:)
    @hook = hook
  end

  def page(query: nil, after: nil)
    filter = query ? search_filter(query) : 'product_status:ACTIVE'
    return { products: [], cursor: nil, delay: 0 } unless filter

    body = request(QUERY, query: filter, after: after)
    connection = body.fetch('data').fetch('productVariants')
    products = serialize(connection.fetch('nodes'), body.fetch('data').fetch('shop').fetch('currencyCode'))
    { products: products, cursor: connection.fetch('pageInfo')['hasNextPage'] ? connection.fetch('pageInfo').fetch('endCursor') : nil,
      delay: throttle_delay(body) }
  end

  private

  def request(query, **variables)
    @client ||= Shopify::ApiContext.admin_client(hook: @hook)
    body = @client.query(query: query, variables: variables).body
    errors = body['errors']
    raise Throttled, 'catalog_throttled' if errors&.any? { |error| error.dig('extensions', 'code') == 'THROTTLED' }
    raise Error, 'catalog_unavailable' if errors.present?

    body
  rescue ShopifyAPI::Errors::HttpResponseError, ShopifyAPI::Errors::MaxHttpRetriesExceededError,
         Shopify::OfflineToken::Error, Faraday::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError,
         Errno::ECONNRESET, Errno::ECONNREFUSED => e
    raise Error, 'catalog_unavailable', cause: e
  end

  def search_filter(query)
    return link_filter(query) if query.match?(%r{\Ahttps?://}i)

    terms = query.split.map { |term| "(#{quote(term)} OR sku:#{quote(term)} OR product_type:#{quote(term)} OR tag:#{quote(term)})" }
    "product_status:ACTIVE AND #{terms.join(' AND ')}"
  end

  def link_filter(query)
    handle = URI.parse(query).path.split('/products/')[1]&.split('/')&.first
    return if handle.blank?

    body = request(HANDLE_QUERY, query: "status:active AND handle:#{quote(handle)}")
    id = body.fetch('data').fetch('products').fetch('nodes').first&.fetch('legacyResourceId')
    "product_status:ACTIVE AND product_id:#{id}" if id
  rescue URI::InvalidURIError
    nil
  end

  def quote(value)
    %("#{value.gsub(/["\\]/) { |character| "\\#{character}" }}")
  end

  def serialize(nodes, currency)
    nodes.select { |node| node.dig('product', 'status') == 'ACTIVE' && node.dig('product', 'onlineStoreUrl').present? }
         .group_by { |node| node.fetch('product').fetch('id') }.map do |_id, variants|
      Shopify::Catalog::ProductSerializer.product(variants.first.fetch('product')).merge(
        'variants' => variants.map { |variant| Shopify::Catalog::ProductSerializer.variant(variant, currency) }
      )
    end
  end

  def throttle_delay(body)
    cost = body.dig('extensions', 'cost')
    return 0 unless cost

    status = cost.fetch('throttleStatus')
    deficit = cost.fetch('requestedQueryCost') - status.fetch('currentlyAvailable')
    [0, (deficit.to_f / status.fetch('restoreRate')).ceil].max
  end
end
