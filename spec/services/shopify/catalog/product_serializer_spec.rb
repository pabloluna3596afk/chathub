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

  context 'with R1 option compatibility checks' do
    let(:red_medium) do
      red.merge('id' => 'red-m', 'title' => 'Rojo / M', 'sku' => 'CAM-R-M',
                'options' => [{ 'name' => 'Color', 'value' => 'Rojo' }, { 'name' => 'Size', 'value' => 'M' }])
    end
    let(:xxl) do
      blue.merge('id' => 'xxl', 'title' => 'Azul / XXL', 'sku' => 'CAM-A-XXL',
                 'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'XXL' }])
    end
    let(:xxxl) do
      blue.merge('id' => 'xxxl', 'title' => 'Azul / XXXL', 'sku' => 'CAM-A-XXXL',
                 'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'XXXL' }])
    end

    it 'does not replace an absent option color with a product tag' do
      product['variants'] = [red_medium]
      result = described_class.search_result([product], query: 'Camisa Azul M')
      expect(result).to include(products: [], incomplete: true, incomplete_reason: 'ambiguous_query')
    end

    it 'does not replace an absent option color with words in a compound product name' do
      product.merge!('title' => 'Camisa Azul', 'variants' => [red_medium])
      result = described_class.search_result([product], query: 'Camisa Azul M')
      expect(result).to include(products: [], incomplete: true, incomplete_reason: 'ambiguous_query')
    end

    it 'matches XXL without matching XXXL first or consuming the variant limit' do
      product['variants'] = Array.new(6) { |index| xxxl.merge('id' => "xxxl#{index}") } + [xxl]
      result = described_class.search_result([product], query: 'Camisa XXL')
      expect(result[:products].first['variants'].pluck('id')).to eq(['xxl'])
      expect(result[:products].first['variants_truncated']).to be(false)
    end

    it 'normalizes case, surrounding whitespace and Unicode width for option equality' do
      product['variants'] = [xxxl, xxl.merge('options' => [{ 'name' => 'Size', 'value' => '  ＸＸＬ  ' }])]
      result = described_class.search_result([product], query: 'Camisa xxl')
      expect(result[:products].first['variants'].pluck('id')).to eq(['xxl'])
    end

    it 'does not use a SKU fragment as a substitute for an incompatible declared size' do
      product['variants'] = [xxxl.merge('sku' => 'CODE-XXL')]
      result = described_class.search_result([product], query: 'Camisa XXL')
      expect(result[:products]).to eq([])
    end

    it 'keeps an exact SKU as an identifier without inferring size from its characters' do
      variant = xxxl.merge('sku' => 'CODE-XXL')
      product['variants'] = [variant]
      result = described_class.search_result([product], query: 'CODE-XXL')
      expect(result[:products].first['variants']).to eq([variant])
    end

    it 'does not confuse a whole numeric size with a decimal size' do
      whole = blue.merge('id' => '42', 'title' => 'Azul / 42', 'sku' => 'CAM-A-42', 'options' => [{ 'name' => 'Size', 'value' => '42' }])
      decimal = blue.merge('id' => '42.5', 'title' => 'Azul / 42.5', 'sku' => 'CAM-A-42.5',
                           'options' => [{ 'name' => 'Size', 'value' => '42.5' }])
      product['variants'] = [decimal, whole]
      result = described_class.search_result([product], query: 'Camisa 42')
      expect(result[:products].first['variants'].pluck('id')).to eq(['42'])
    end

    it 'keeps full compound product names and product types searchable as product identifiers' do
      product.merge!('title' => 'Camisa de lino', 'product_type' => 'Camisas formales', 'variants' => [red_medium])
      ['Camisa de lino', 'Camisas formales'].each do |query|
        result = described_class.search_result([product], query: query)
        expect(result[:products].first['variants']).to eq([red_medium])
      end
    end

    it 'matches complete option words without treating part of a word as a color' do
      navy = blue.merge('id' => 'navy', 'title' => 'Azul marino / M', 'options' => [{ 'name' => 'Color', 'value' => 'Azul marino' }])
      other = blue.merge('id' => 'other', 'title' => 'Azulado / M', 'options' => [{ 'name' => 'Color', 'value' => 'Azulado' }])
      product['variants'] = [other, navy]
      result = described_class.search_result([product], query: 'Camisa Azul')
      expect(result[:products].first['variants'].pluck('id')).to eq(['navy'])
    end
  end
end
