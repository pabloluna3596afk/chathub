require 'rails_helper'

RSpec.describe Shopify::Catalog::Client do
  let(:hook) { build(:integrations_hook, :shopify) }
  let(:client) { instance_double(ShopifyAPI::Clients::Graphql::Admin) }
  let(:node) do
    {
      'id' => 'gid://shopify/ProductVariant/1', 'title' => 'Azul / M', 'sku' => 'CAM-M', 'price' => '29.90',
      'compareAtPrice' => '39.90', 'availableForSale' => true, 'inventoryQuantity' => 8,
      'selectedOptions' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'M' }],
      'product' => { 'id' => 'gid://shopify/Product/1', 'title' => 'Camisa', 'description' => 'a' * 500,
                     'status' => 'ACTIVE', 'onlineStoreUrl' => 'https://ropa.com/products/camisa', 'productType' => 'Camisas',
                     'tags' => ['algodon'], 'featuredImage' => { 'url' => 'https://cdn.shopify.com/camisa.jpg' },
                     'collections' => { 'nodes' => [{ 'id' => 'gid://shopify/Collection/1', 'title' => 'Verano' }] } }
    }
  end
  let(:body) do
    { 'data' => { 'shop' => { 'currencyCode' => 'USD' },
                  'productVariants' => { 'nodes' => [node], 'pageInfo' => { 'hasNextPage' => false, 'endCursor' => 'c1' } } },
      'extensions' => { 'cost' => { 'requestedQueryCost' => 100,
                                    'throttleStatus' => { 'currentlyAvailable' => 50, 'restoreRate' => 25 } } } }
  end

  before do
    allow(Shopify::ApiContext).to receive(:admin_client).with(hook: hook).and_return(client)
    allow(client).to receive(:query).and_return(instance_double(ShopifyAPI::Clients::HttpResponse, body: body))
  end

  it 'serializes real prices, base currency, availability, collections and option names' do
    result = described_class.new(hook: hook).page(query: 'Camisa Azul')
    product = result[:products].first
    expect(product['description'].length).to eq(240)
    expect(product['collections']).to eq([{ 'id' => 'gid://shopify/Collection/1', 'title' => 'Verano' }])
    expect(product['variants'].first).to include('price' => '29.90', 'compare_at_price' => '39.90', 'currency' => 'USD',
                                                 'available' => true, 'inventory_quantity' => 8, 'options' => node['selectedOptions'])
    expect(result).to include(cursor: nil, delay: 2, cost: 100, next_cost: 100)
  end

  it 'excludes draft and non-storefront products' do
    node['product']['status'] = 'DRAFT'
    expect(described_class.new(hook: hook).page[:products]).to eq([])
    node['product']['status'] = 'ACTIVE'
    node['product']['onlineStoreUrl'] = nil
    expect(described_class.new(hook: hook).page[:products]).to eq([])
  end

  it 'uses paginated variants so a SKU beyond the first product variants can be synced' do
    body['data']['productVariants']['pageInfo']['hasNextPage'] = true
    result = described_class.new(hook: hook).page(after: 'previous')
    expect(result[:cursor]).to eq('c1')
    expect(client).to have_received(:query).with(query: described_class::QUERY,
                                                 variables: { query: described_class::PUBLIC_FILTER, after: 'previous' })
  end

  it 'escapes filter syntax instead of accepting caller search operators' do
    described_class.new(hook: hook).page(query: 'sku:"x" OR status:draft')
    expect(client).to have_received(:query) do |**arguments|
      expect(arguments[:variables][:query]).to include('"sku:\\"x\\""', '"status:draft"')
      expect(arguments[:variables][:query]).to start_with('product_status:ACTIVE AND published_status:published AND ')
    end
  end

  it 'resolves product links using a handle lookup without fetching the supplied URL' do
    handle_body = { 'data' => { 'products' => { 'nodes' => [{ 'legacyResourceId' => '1' }] } },
                    'extensions' => { 'cost' => { 'requestedQueryCost' => 2 } } }
    allow(client).to receive(:query).with(query: described_class::HANDLE_QUERY,
                                          variables: { query: 'status:active AND published_status:published AND handle:"camisa"' })
                                    .and_return(instance_double(ShopifyAPI::Clients::HttpResponse, body: handle_body))
    described_class.new(hook: hook).page(query: 'https://ropa.com/products/camisa?variant=2')
    expect(client).to have_received(:query).with(query: described_class::QUERY,
                                                 variables: { query: "#{described_class::PUBLIC_FILTER} AND product_id:1", after: nil })
  end

  it 'includes the handle lookup in the cost budget and reuses it across pages' do
    handle_body = { 'data' => { 'products' => { 'nodes' => [{ 'legacyResourceId' => '1' }] } },
                    'extensions' => { 'cost' => { 'requestedQueryCost' => 2 } } }
    allow(client).to receive(:query).with(query: described_class::HANDLE_QUERY,
                                          variables: { query: 'status:active AND published_status:published AND handle:"camisa"' })
                                    .and_return(instance_double(ShopifyAPI::Clients::HttpResponse, body: handle_body))
    service = described_class.new(hook: hook)
    expect(service.page(query: 'https://ropa.com/products/camisa')[:cost]).to eq(102)
    expect(service.page(query: 'https://ropa.com/products/camisa', after: 'c1')[:cost]).to eq(100)
    expect(client).to have_received(:query).with(query: described_class::HANDLE_QUERY, variables: anything).once
  end

  it 'raises a recoverable throttle error without retrying or serving partial data' do
    body['errors'] = [{ 'extensions' => { 'code' => 'THROTTLED' } }]
    expect { described_class.new(hook: hook).page }.to raise_error(described_class::Throttled)
    expect(client).to have_received(:query).once
  end

  it 'rejects GraphQL access errors' do
    body['errors'] = [{ 'extensions' => { 'code' => 'ACCESS_DENIED' } }]
    expect { described_class.new(hook: hook).page }.to raise_error(described_class::Error)
  end

  it 'reaches a later published product using the real client and live paginator' do
    body['extensions']['cost']['throttleStatus']['currentlyAvailable'] = 1000
    first = body.deep_dup
    first['data']['productVariants']['nodes'].first['product']['onlineStoreUrl'] = nil
    first['data']['productVariants']['pageInfo']['hasNextPage'] = true
    allow(client).to receive(:query).and_return(instance_double(ShopifyAPI::Clients::HttpResponse, body: first),
                                                instance_double(ShopifyAPI::Clients::HttpResponse, body: body))
    result = Shopify::Catalog::LiveSearch.new(hook: hook).perform(query: 'Camisa')
    expect(result[:products].first['id']).to eq(node['product']['id'])
    expect(result).to include(incomplete: false, incomplete_reason: nil)
    expect(client).to have_received(:query).with(query: described_class::QUERY,
                                                 variables: hash_including(after: 'c1')).once
  end
end
