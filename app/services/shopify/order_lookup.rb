class Shopify::OrderLookup
  QUERY = <<~GRAPHQL.freeze
    query CustomerOrders($customerQuery: String!, $orderLimit: Int!) {
      customers(first: 2, query: $customerQuery) {
        nodes {
          id
          email
          phone
          orders(first: $orderLimit, sortKey: CREATED_AT, reverse: true) {
            nodes {
              legacyResourceId
              email
              createdAt
              displayFinancialStatus
              displayFulfillmentStatus
              totalPriceSet {
                shopMoney {
                  amount
                  currencyCode
                }
              }
            }
          }
        }
      }
    }
  GRAPHQL
  ORDER_LIMIT = 50
  FULFILLMENT_STATUSES = {
    'FULFILLED' => 'fulfilled',
    'PARTIALLY_FULFILLED' => 'partial',
    'UNFULFILLED' => 'unfulfilled',
    'RESTOCKED' => 'restocked'
  }.freeze

  class ProviderError < StandardError; end
  class AmbiguousCustomer < ProviderError; end

  def initialize(hook:, contact:, customer_id: nil)
    @hook = hook
    @contact = contact
    @customer_id = customer_id
  end

  def perform
    return [] if contact.email.blank? && contact.phone_number.blank?

    response = client.query(query: QUERY, variables: { customerQuery: customer_query, orderLimit: ORDER_LIMIT })
    body = response.body
    raise ProviderError, 'Shopify could not load orders. Check customer data access and reconnect if required.' if body['errors'].present?

    customers = body.fetch('data').fetch('customers').fetch('nodes').select { |candidate| exact_match?(candidate) }
    if customers.many? && @customer_id.blank?
      raise AmbiguousCustomer, 'Multiple Shopify customers match. Select a customer before viewing orders.'
    end
    customer = @customer_id ? customers.find { |item| item.fetch('id') == @customer_id } : customers.first
    return [] unless customer

    customer.fetch('orders').fetch('nodes').map { |order| format_order(order) }
  end

  private

  attr_reader :hook, :contact

  def client
    Shopify::ApiContext.admin_client(hook: hook)
  end

  def exact_match?(customer)
    email_matches = contact.email.present? && customer['email'].present? && contact.email.strip.casecmp?(customer['email'].strip)
    phone_matches = contact.phone_number.present? && customer['phone'].present? &&
                    contact.phone_number.gsub(/[^0-9]/, '') == customer['phone'].gsub(/[^0-9]/, '')
    email_matches || phone_matches
  end

  def customer_query
    filters = { email: contact.email, phone: contact.phone_number }.compact_blank
    filters.map do |field, value|
      escaped_value = value.gsub(/["\\]/) { |character| "\\#{character}" }
      %(#{field}:"#{escaped_value}")
    end.join(' OR ')
  end

  def format_order(order)
    id = Integer(order.fetch('legacyResourceId'))
    money = order.fetch('totalPriceSet').fetch('shopMoney')
    {
      id: id,
      email: order.fetch('email'),
      created_at: order.fetch('createdAt'),
      total_price: money.fetch('amount'),
      currency: money.fetch('currencyCode'),
      fulfillment_status: FULFILLMENT_STATUSES[order.fetch('displayFulfillmentStatus')],
      financial_status: order.fetch('displayFinancialStatus')&.downcase,
      admin_url: "https://#{hook.reference_id}/admin/orders/#{id}"
    }
  end
end
