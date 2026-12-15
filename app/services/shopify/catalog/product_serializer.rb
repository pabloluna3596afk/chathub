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

  def self.search_result(products, query:)
    matches = matching(products, query: query)
    ambiguous = products.any? { |product| unresolved_query?(product, query) }
    {
      products: matches.first(PRODUCT_LIMIT).map do |product|
        variants = product.fetch('variants')
        product.merge('variants' => variants.first(VARIANT_LIMIT), 'variants_truncated' => variants.size > VARIANT_LIMIT)
      end,
      products_truncated: matches.size > PRODUCT_LIMIT,
      incomplete: ambiguous, incomplete_reason: ambiguous ? 'ambiguous_query' : nil
    }
  end

  def self.matching(products, query:)
    products.filter_map do |product|
      variants = matching_variants(product, query)
      product.merge('variants' => variants) if variants.any?
    end
  end

  def self.matching_variants(product, query)
    terms = variant_terms(product, query)
    product.fetch('variants').select { |variant| terms.all? { |term| variant_term_matches?(variant, term) } }
  end

  def self.variant_terms(product, query)
    return [] if query.match?(%r{\Ahttps?://}i)

    normalized = normalize(query)
    return [] if product_identifier?(product, normalized)

    normalized.split.reject do |term|
      product_identifier?(product, term)
    end
  end

  def self.unresolved_query?(product, query)
    variant_terms(product, query).any? do |term|
      product['variants'].none? { |variant| variant_term_matches?(variant, term) }
    end
  end

  def self.product_identifier?(product, query)
    [product['title'], product['product_type']].compact.any? { |value| normalize(value) == query } &&
      product['variants'].none? { |variant| variant_term_matches?(variant, query) }
  end

  def self.variant_term_matches?(variant, term)
    sku = variant['sku']
    (sku && normalize(sku) == term) || matches_term?(variant['options'].pluck('value'), term)
  end

  def self.matches_term?(values, term)
    values.compact.any? do |value|
      text = normalize(value)
      text == term || text.split.include?(term)
    end
  end

  def self.normalize(value)
    value.unicode_normalize(:nfkc).downcase.split.join(' ')
  end

  def self.search_text(product)
    variants = product['variants'].map { |variant| [variant['title'], variant['sku'], variant['options'].pluck('value')] }
    [product['title'], product['url'], product['product_type'], product['tags'],
     product['collections'].pluck('title'), variants].flatten.compact.join(' ')
  end
end
