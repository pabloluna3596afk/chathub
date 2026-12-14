require 'rails_helper'

RSpec.describe Shopify::Catalog::ProductSerializer do
  let(:red) do
    { 'id' => '1', 'title' => 'Rojo / L', 'sku' => 'CAM-R-L', 'price' => '19.90',
      'options' => [{ 'name' => 'Color', 'value' => 'Rojo' }, { 'name' => 'Size', 'value' => 'L' }] }
  end
  let(:blue) do
    { 'id' => '6', 'title' => 'Azul / M', 'sku' => 'CAM-A-M', 'price' => '39.90',
      'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'M' }] }
  end
  let(:product) do
    { 'id' => 'p1', 'title' => 'Camisa', 'product_type' => 'Camisas', 'url' => 'https://ropa.com/products/camisa',
      'tags' => %w[Azul Rojo], 'collections' => [{ 'title' => 'Verano' }],
      'variants' => Array.new(5) { |index| red.merge('id' => index.to_s) } + [blue] }
  end

  ['Camisa Azul M', 'Camisa CAM-A-M'].each do |query|
    it "returns the sixth variant for #{query} without requiring the product name in variant data" do
      result = described_class.search_result([product], query: query)
      expect(result[:products].first['variants']).to eq([blue])
      expect(result[:products].first['variants_truncated']).to be(false)
    end
  end

  it 'does not combine color from one variant with size from another, even when color also appears in product tags' do
    expect(described_class.search_result([product], query: 'Camisa Azul L')[:products]).to eq([])
  end

  it 'does not match size M inside CAM or Camisa' do
    product['variants'] = [red]
    expect(described_class.search_result([product], query: 'Camisa M')[:products]).to eq([])
  end

  it 'selects an exact SKU over a different SKU with the same prefix' do
    product['variants'] << blue.merge('id' => '7', 'sku' => 'CAM-A-M2')
    result = described_class.search_result([product], query: 'Camisa CAM-A-M')
    expect(result[:products].first['variants']).to eq([blue])
  end

  it 'indicates known product and variant truncation after filtering' do
    products = Array.new(6) { |index| product.merge('id' => index.to_s) }
    result = described_class.search_result(products, query: 'Camisa')
    expect(result[:products].size).to eq(5)
    expect(result[:products].first['variants'].size).to eq(5)
    expect(result[:products].first['variants_truncated']).to be(true)
    expect(result[:products_truncated]).to be(true)
  end

  it 'does not mark exact limits as truncated' do
    product['variants'] = [red] * 5
    result = described_class.search_result([product] * 5, query: 'Camisa')
    expect(result[:products_truncated]).to be(false)
    expect(result[:products].pluck('variants_truncated')).to all(be(false))
  end
end
