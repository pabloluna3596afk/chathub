class Shopify::FulfillmentOrderLookup
  QUERY = <<~GRAPHQL.freeze
    query FulfillmentOrderIdentity($id: ID!) {
      order(id: $id) {
        id
        name
        customer { id }
      }
    }
  GRAPHQL

  attr_reader :omission

  def initialize(hook:, payload:)
    @hook = hook
    @payload = payload
  end

  def perform
    order_id = @payload['order_id']
    return omit('missing_order') unless order_id.is_a?(Integer) && order_id.positive?

    gid = "gid://shopify/Order/#{order_id}"
    order = fetch_order(gid)
    return omit('order_not_found') unless order && order.fetch('id') == gid

    customer_id = order.dig('customer', 'id')
    return omit('missing_customer') unless customer_id&.match?(%r{\Agid://shopify/Customer/\d+\z})

    @payload.merge('name' => order['name'], 'order_number' => order['name'],
                   'customer' => { 'admin_graphql_api_id' => customer_id, 'id' => customer_id.split('/').last.to_i })
  end

  private

  def fetch_order(gid)
    response = Shopify::ApiContext.admin_client(hook: @hook).query(query: QUERY, variables: { id: gid })
    raise Shopify::OrderLookup::ProviderError, 'Shopify could not verify fulfillment order identity' if response.body['errors'].present?

    response.body.fetch('data').fetch('order')
  rescue ShopifyAPI::Errors::HttpResponseError, Net::OpenTimeout, Net::ReadTimeout => e
    raise Shopify::OrderLookup::ProviderError, e.class.name
  end

  def omit(reason)
    @omission = reason
    nil
  end
end
