class Shopify::Catalog::ProductSerializer
  PRODUCT_LIMIT = 5
  VARIANT_LIMIT = 5
  DESCRIPTION_LIMIT = 240

  def self.product(node)
    {
      'id' => node.fetch('id'), 'title' => node.fetch('title'),
      'description' => node.fetch('description').truncate(DESCRIPTION_LIMIT),
      'url' => node.fetch('onlineStoreUrl'), 'image_url' => node.dig('featuredImage', 'url'),
      'product_type' => node.fetch('productType'), 'tags' => node.fetch('tags').first(20),
      'collections' => node.fetch('collections').fetch('nodes').map { |item| item.slice('id', 'title') }, 'variants' => []
    }
  end

  def self.variant(node, currency)
    {
      'id' => node.fetch('id'), 'title' => node.fetch('title'), 'sku' => node['sku'],
      'options' => node.fetch('selectedOptions').map { |option| option.slice('name', 'value') },
      'price' => node.fetch('price'), 'compare_at_price' => node['compareAtPrice'], 'currency' => currency,
      'available' => node.fetch('availableForSale'), 'inventory_quantity' => node['inventoryQuantity']
    }
  end

  def self.compact(products, query: nil)
    products.first(PRODUCT_LIMIT).map do |product|
      variants = product.fetch('variants')
      variants = matching_variants(variants, query) if query
      product.merge('variants' => variants.first(VARIANT_LIMIT))
    end
  end

  def self.matching_variants(variants, query)
    terms = query.downcase.split
    ranked = variants.map do |variant|
      [variant, variant_relevance(variant, terms)]
    end
    matches = ranked.select { |_variant, score| score.positive? }.sort_by { |_variant, score| -score }.map(&:first)
    matches.presence || variants
  end

  def self.variant_relevance(variant, terms)
    values = [variant['title'], variant['sku'], *variant['options'].pluck('value')].compact.map(&:downcase)
    terms.sum { |term| values.count { |value| value.include?(term) } + values.count(term) }
  end

  def self.search_text(product)
    variants = product['variants'].map { |variant| [variant['title'], variant['sku'], variant['options'].pluck('value')] }
    [product['title'], product['url'], product['product_type'], product['tags'],
     product['collections'].pluck('title'), variants].flatten.compact.join(' ')
  end
end
