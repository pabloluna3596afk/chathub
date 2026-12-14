require 'rails_helper'

RSpec.describe Shopify::Catalog::LiveSearch do
  let(:hook) { build(:integrations_hook, :shopify) }
  let(:client) { instance_double(Shopify::Catalog::Client) }
  let(:product) do
    { 'id' => 'p1', 'title' => 'Camisa', 'product_type' => 'Camisas', 'url' => 'https://ropa.com/products/camisa',
      'tags' => [], 'collections' => [],
      'variants' => [{ 'id' => 'v1', 'title' => 'Azul / M', 'sku' => 'CAM-A-M', 'price' => '39.90',
                       'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'M' }] }] }
  end
  let(:first_page) { { products: [], cursor: 'second', delay: 0, cost: 100, next_cost: 100 } }
  let(:last_page) { { products: [product], cursor: nil, delay: 0, cost: 100, next_cost: 100 } }

  before do
    allow(Shopify::Catalog::Client).to receive(:new).with(hook: hook).and_return(client)
    allow(client).to receive(:page).with(query: 'Camisa', after: nil).and_return(first_page)
    allow(client).to receive(:page).with(query: 'Camisa', after: 'second').and_return(last_page)
  end

  it 'continues an empty page to a published match on a later page' do
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result[:products].first['id']).to eq('p1')
    expect(result).to include(incomplete: false, incomplete_reason: nil, products_truncated: false)
    expect(client).to have_received(:page).with(query: 'Camisa', after: 'second')
  end

  it 'merges variants for the same product across pages before choosing a variant' do
    first_page[:products] = [product.merge('variants' => [product['variants'].first.merge('id' => 'v0', 'title' => 'Rojo / L',
                                                                                          'sku' => 'CAM-R-L', 'options' => [])])]
    allow(client).to receive(:page).with(query: 'Camisa Azul M', after: nil).and_return(first_page)
    allow(client).to receive(:page).with(query: 'Camisa Azul M', after: 'second').and_return(last_page)
    result = described_class.new(hook: hook).perform(query: 'Camisa Azul M')
    expect(result[:products].first['variants'].pluck('id')).to eq(['v1'])
    expect(result[:products].size).to eq(1)
  end

  it 'continues when the first page contains only variants of the first product' do
    first_page[:products] = [product]
    second = product.merge('id' => 'p2')
    last_page[:products] = [second]
    expect(described_class.new(hook: hook).perform(query: 'Camisa')[:products].pluck('id')).to eq(%w[p1 p2])
  end

  it 'reports an incomplete empty search when the page budget is exhausted' do
    last_page.merge!(products: [], cursor: 'third')
    allow(client).to receive(:page).with(query: 'Camisa', after: 'third').and_return(last_page.merge(cursor: 'fourth'))
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result).to include(products: [], incomplete: true, incomplete_reason: 'page_budget')
    expect(client).to have_received(:page).exactly(3).times
  end

  it 'stops before the next page exceeds the GraphQL cost budget' do
    first_page.merge!(cost: 600, next_cost: 600)
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result).to include(products: [], incomplete: true, incomplete_reason: 'cost_budget')
    expect(client).to have_received(:page).once
  end

  it 'does not sleep or continue when the provider lacks immediate throttle budget' do
    first_page[:delay] = 2
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result).to include(incomplete: true, incomplete_reason: 'throttled')
    expect(client).to have_received(:page).once
  end

  it 'retains results with an explicit incomplete indicator after a later page is throttled' do
    first_page[:products] = [product]
    allow(client).to receive(:page).with(query: 'Camisa', after: 'second').and_raise(Shopify::Catalog::Client::Throttled)
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result).to include(incomplete: true, incomplete_reason: 'throttled')
    expect(result[:products].pluck('id')).to eq(['p1'])
  end

  it 'propagates a throttle on the first page as a recoverable provider error' do
    allow(client).to receive(:page).with(query: 'Camisa', after: nil).and_raise(Shopify::Catalog::Client::Throttled)
    expect { described_class.new(hook: hook).perform(query: 'Camisa') }.to raise_error(Shopify::Catalog::Client::Throttled)
  end

  it 'stops after a known sixth product and indicates output truncation and the unvisited cursor separately' do
    first_page[:products] = Array.new(6) { |index| product.merge('id' => "p#{index}") }
    result = described_class.new(hook: hook).perform(query: 'Camisa')
    expect(result).to include(products_truncated: true, incomplete: true, incomplete_reason: 'result_limit')
    expect(result[:products].size).to eq(5)
    expect(client).to have_received(:page).once
  end

  it 'retains ambiguity after exhausting pages instead of replacing it with an exhaustive empty response' do
    last_page[:products] = [product.merge('tags' => ['Rojo'])]
    allow(client).to receive(:page).with(query: 'Camisa Rojo M', after: nil).and_return(first_page)
    allow(client).to receive(:page).with(query: 'Camisa Rojo M', after: 'second').and_return(last_page)
    result = described_class.new(hook: hook).perform(query: 'Camisa Rojo M')
    expect(result).to include(products: [], incomplete: true, incomplete_reason: 'ambiguous_query')
  end
end
