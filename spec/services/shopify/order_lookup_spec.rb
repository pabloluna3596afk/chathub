require 'rails_helper'

RSpec.describe Shopify::OrderLookup do
  let(:hook) { instance_double(Integrations::Hook, reference_id: 'ropa-demo.myshopify.com', settings: { 'installation_generation' => 'demo' }) }
  let(:contact) do
    instance_double(Contact, email: 'compras@example.test', phone_number: nil, shopify_customer: nil,
                             attributes: { 'email' => 'compras@example.test', 'phone_number' => nil })
  end
  let(:client) { instance_double(ShopifyAPI::Clients::Graphql::Admin, query: instance_double(ShopifyAPI::Clients::HttpResponse, body: body)) }
  let(:line_item) do
    { 'id' => 'gid://shopify/LineItem/1', 'title' => 'Camisa de lino', 'variantTitle' => 'M / Azul', 'quantity' => 2,
      'originalUnitPriceSet' => { 'shopMoney' => { 'amount' => '24.50', 'currencyCode' => 'USD' } },
      'image' => { 'url' => 'https://cdn.shopify.com/camisa.jpg' } }
  end
  let(:items) { [line_item] }
  let(:has_more) { false }
  let(:order) do
    { 'legacyResourceId' => '1001', 'name' => '#1001', 'email' => 'compras@example.test', 'createdAt' => '2026-12-15T12:00:00Z',
      'displayFinancialStatus' => 'PAID', 'displayFulfillmentStatus' => 'UNFULFILLED',
      'totalPriceSet' => { 'shopMoney' => { 'amount' => '49.00', 'currencyCode' => 'USD' } },
      'lineItems' => { 'nodes' => items, 'pageInfo' => { 'hasNextPage' => has_more } }, 'fulfillments' => [] }
  end
  let(:body) do
    { 'data' => { 'customers' => { 'nodes' => [
      { 'id' => 'gid://shopify/Customer/1', 'email' => 'compras@example.test', 'phone' => nil,
        'orders' => { 'nodes' => [order], 'pageInfo' => { 'hasNextPage' => false, 'endCursor' => nil } } }
    ] } } }
  end
  let(:lookup) { described_class.new(hook: hook, contact: contact) }

  before do
    allow(Shopify::ApiContext).to receive(:admin_client).with(hook: hook).and_return(client)
  end

  it 'returns the purchased variant, original unit price, quantity and thumbnail in one existing query' do
    result = lookup.perform.sole

    expect(result[:line_items]).to eq([{ id: 'gid://shopify/LineItem/1', title: 'Camisa de lino', variant_title: 'M / Azul',
                                         quantity: 2, unit_price: '24.50', currency: 'USD', image_url: 'https://cdn.shopify.com/camisa.jpg' }])
    expect(result).to include(fulfillment_status: 'unfulfilled', financial_status: 'paid')
    expect(client).to have_received(:query).once.with(query: described_class::QUERY,
                                                      variables: { customerQuery: 'email:"compras@example.test"', orderLimit: 5, after: nil })
    expect(described_class::QUERY).not_to match(/shippingAddress|billingAddress|customAttributes|read_all_orders/)
  end

  [0, 3, 12].each do |count|
    context "with #{count} items" do
      let(:items) { Array.new(count) { |index| line_item.merge('id' => "gid://shopify/LineItem/#{index}") } }

      it 'preserves every returned item' do
        expect(lookup.perform.sole.fetch(:line_items).length).to eq(count)
      end
    end
  end

  context 'when a custom or deleted variant has no image or variant title' do
    let(:line_item) { super().merge('image' => nil, 'variantTitle' => nil) }

    it 'keeps the ordered item without requiring the current product' do
      expect(lookup.perform.sole.fetch(:line_items).sole).to include(title: 'Camisa de lino', image_url: nil, variant_title: nil)
    end
  end

  context 'when an order has more than 15 items' do
    let(:has_more) { true }
    let(:items) { Array.new(15) { |index| line_item.merge('id' => "gid://shopify/LineItem/#{index}") } }

    it 'loads the remaining items during the lookup, without a render request' do
      order.fetch('lineItems').fetch('pageInfo')['endCursor'] = 'item-15'
      remaining = { 'data' => { 'order' => { 'lineItems' => {
        'nodes' => [line_item.merge('id' => 'gid://shopify/LineItem/16')],
        'pageInfo' => { 'hasNextPage' => false, 'endCursor' => nil }
      } } } }
      allow(client).to receive(:query).with(query: Shopify::CustomerOrdersQuery::ITEMS_QUERY,
                                            variables: { orderId: 'gid://shopify/Order/1001', after: 'item-15' })
                                      .and_return(instance_double(ShopifyAPI::Clients::HttpResponse, body: remaining))

      expect(lookup.perform.sole.fetch(:line_items).size).to eq(16)
      expect(client).to have_received(:query).twice
    end
  end

  context 'when Shopify rejects the query' do
    let(:body) { { 'errors' => [{ 'message' => 'Throttled' }] } }

    it 'uses the existing provider error path instead of returning an empty order' do
      expect { lookup.perform }.to(raise_error { |error| expect(error.class.name).to eq('Shopify::OrderLookup::ProviderError') })
    end
  end

  it 'loads later pages through the same lookup and keeps the 50-order limit' do
    pages = Array.new(11) do |page_index|
      page_body = body.deep_dup
      page_body['extensions'] = { 'cost' => { 'requestedQueryCost' => 600,
                                              'throttleStatus' => { 'currentlyAvailable' => 100, 'restoreRate' => 100 } } }
      page = page_body.fetch('data').fetch('customers').fetch('nodes').sole.fetch('orders')
      page['nodes'] = Array.new(5) { |index| order.merge('legacyResourceId' => ((page_index * 5) + index + 1).to_s) }
      page['pageInfo'] = { 'hasNextPage' => true, 'endCursor' => "page-#{page_index + 1}" }
      instance_double(ShopifyAPI::Clients::HttpResponse, body: page_body)
    end
    allow(client).to receive(:query).and_return(*pages)
    allow(lookup).to receive(:sleep)

    expect(lookup.perform.pluck(:id)).to eq((1..50).to_a)
    expect(client).to have_received(:query).exactly(10).times
    expect(lookup).to have_received(:sleep).with(5.0).exactly(9).times
    expect(client).to have_received(:query).with(query: described_class::QUERY,
                                                 variables: { customerQuery: 'email:"compras@example.test"', orderLimit: 5, after: 'page-9' })
  end
end
