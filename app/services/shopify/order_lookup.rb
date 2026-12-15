class Shopify::OrderLookup
  QUERY = Shopify::CustomerOrdersQuery::QUERY
  CUSTOMER_QUERY = Shopify::CustomerOrdersQuery::CUSTOMER_QUERY
  ORDER_LIMIT = 50
  ORDER_PAGE_SIZE = 5
  FULFILLMENT_STATUSES = {
    'FULFILLED' => 'fulfilled',
    'PARTIALLY_FULFILLED' => 'partial',
    'RESTOCKED' => 'restocked',
    'UNFULFILLED' => 'unfulfilled'
  }.freeze

  class ProviderError < StandardError; end

  class AmbiguousCustomer < ProviderError
    attr_reader :customers

    def initialize(customers)
      @customers = customers.map { |customer| customer.slice('id', 'displayName', 'email', 'phone') }
      super('Multiple Shopify customers match. Select a customer before viewing orders.')
    end

    def customer_ids
      customers.pluck('id')
    end
  end

  attr_reader :selected_customer_id

  def initialize(hook:, contact:, customer_id: nil, remember_customer: false)
    @hook = hook
    @contact = contact
    @customer_id = customer_id
    @remember_customer = remember_customer
    @contact_identity = contact.attributes.slice(*Shopify::CustomerSelection::IDENTITY_FIELDS)
    @installation_generation = hook.settings.fetch('installation_generation')
  end

  def perform
    return [] if contact.email.blank? && contact.phone_number.blank?

    customer = resolve_customer(customer_nodes(QUERY, orderLimit: ORDER_PAGE_SIZE, after: nil))
    return [] unless customer

    @selected_customer_id = customer.fetch('id')
    order_pages(customer.fetch('orders')).map { |order| format_order(order) }
  end

  def customers
    return { customers: [], requires_selection: false } if contact.email.blank? && contact.phone_number.blank?

    matches = customer_nodes(CUSTOMER_QUERY).select { |candidate| exact_match?(candidate) }
    { customers: matches.map { |customer| customer.slice('id', 'displayName', 'email', 'phone') }, requires_selection: ambiguous?(matches) }
  end

  private

  attr_reader :hook, :contact

  def client
    Shopify::ApiContext.admin_client(hook: hook)
  end

  def customer_nodes(query, **variables)
    query_body(query, customerQuery: customer_query, **variables).fetch('data').fetch('customers').fetch('nodes')
  end

  def query_body(query, **variables)
    wait_for_query_budget
    response = client.query(query: query, variables: variables)
    body = response.body
    raise ProviderError, 'Shopify could not load customer data. Check customer data access and reconnect if required.' if body['errors'].present?

    @query_cost = body.dig('extensions', 'cost')
    body
  end

  def order_pages(page)
    orders = page.fetch('nodes')
    while page.fetch('pageInfo').fetch('hasNextPage') && orders.length < ORDER_LIMIT
      customers = customer_nodes(QUERY, orderLimit: ORDER_PAGE_SIZE, after: page.fetch('pageInfo').fetch('endCursor'))
      customer = customers.find { |candidate| candidate.fetch('id') == selected_customer_id }
      raise ProviderError, 'Shopify customer is no longer available.' unless customer

      page = customer.fetch('orders')
      orders.concat(page.fetch('nodes'))
    end
    orders.first(ORDER_LIMIT)
  end

  def order_line_items(order)
    page = order.fetch('lineItems')
    items = page.fetch('nodes')
    while page.fetch('pageInfo').fetch('hasNextPage')
      body = query_body(Shopify::CustomerOrdersQuery::ITEMS_QUERY,
                        orderId: "gid://shopify/Order/#{order.fetch('legacyResourceId')}", after: page.fetch('pageInfo').fetch('endCursor'))
      page = body.fetch('data').fetch('order').fetch('lineItems')
      items.concat(page.fetch('nodes'))
    end
    items.map { |item| format_line_item(item) }
  end

  def wait_for_query_budget
    return unless @query_cost

    throttle = @query_cost.fetch('throttleStatus')
    deficit = @query_cost.fetch('requestedQueryCost') - throttle.fetch('currentlyAvailable')
    sleep(deficit.fdiv(throttle.fetch('restoreRate'))) if deficit.positive?
  end

  def resolve_customer(candidates)
    customers = candidates.select { |candidate| exact_match?(candidate) }
    return explicitly_selected_customer(customers) if @customer_id

    selected = remembered_customer(customers)
    return selected if selected

    raise AmbiguousCustomer, customers if ambiguous?(customers)

    customers.first
  end

  def explicitly_selected_customer(customers)
    selected = customers.find { |item| item.fetch('id') == @customer_id }
    remember_customer(selected.fetch('id')) if selected && @remember_customer
    selected
  end

  def remembered_customer(customers)
    selection = contact.shopify_customer
    saved_id = saved_customer_id(selection)
    return unless saved_id

    selected = customers.find { |item| item.fetch('id') == saved_id }
    clear_selection(selection) unless selected
    selected
  end

  def saved_customer_id(selection)
    return if selection.blank?
    if selection.is_a?(Hash) && selection['shop'] == hook.reference_id && selection['generation'] == hook.settings.fetch('installation_generation')
      return selection['id']
    end

    clear_selection(selection)
    nil
  end

  def clear_selection(selection)
    Shopify::CustomerSelection.new(hook: hook, contact: contact).clear(expected: selection)
  end

  def remember_customer(customer_id)
    Shopify::CustomerSelection.new(hook: hook, contact: contact)
                              .remember(customer_id: customer_id, identity: @contact_identity, generation: @installation_generation)
  end

  def ambiguous?(customers)
    customers.many? || customers.any? { |customer| matching_identities(customer).include?(false) }
  end

  def exact_match?(customer)
    matching_identities(customer).include?(true)
  end

  def matching_identities(customer)
    email = contact.email.strip.casecmp?(customer['email'].strip) if contact.email.present? && customer['email'].present?
    if contact.phone_number.present? && customer['phone'].present?
      phone = contact.phone_number.gsub(/[^0-9]/, '') == customer['phone'].gsub(/[^0-9]/, '')
    end
    [email, phone]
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
      admin_url: "https://#{hook.reference_id}/admin/orders/#{id}",
      name: order['name'],
      line_items: order_line_items(order),
      fulfillments: Array(order['fulfillments']).map { |fulfillment| format_fulfillment(fulfillment) }
    }
  end

  def format_fulfillment(fulfillment)
    { id: fulfillment.fetch('id'), status: fulfillment.fetch('status'),
      tracking_info: fulfillment.fetch('trackingInfo').map do |tracking|
        { company: tracking['company'], number: tracking['number'], url: secure_tracking_url(tracking['url']) }
      end }
  end

  def format_line_item(item)
    money = item.fetch('originalUnitPriceSet').fetch('shopMoney')
    { id: item.fetch('id'), title: item.fetch('title'), variant_title: item['variantTitle'],
      quantity: item.fetch('quantity'), unit_price: money.fetch('amount'), currency: money.fetch('currencyCode'),
      image_url: item.dig('image', 'url') }
  end

  def secure_tracking_url(value)
    return if value.blank?

    uri = URI.parse(value)
    value if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?
  rescue URI::InvalidURIError
    nil
  end
end
