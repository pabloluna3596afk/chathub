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
    {
      products: matches.first(PRODUCT_LIMIT).map do |product|
        variants = product.fetch('variants')
        product.merge('variants' => variants.first(VARIANT_LIMIT), 'variants_truncated' => variants.size > VARIANT_LIMIT)
      end,
      products_truncated: matches.size > PRODUCT_LIMIT
    }
  end

  def self.matching(products, query:)
    products.filter_map do |product|
      variants = matching_variants(product, query)
      product.merge('variants' => variants) if variants.any?
    end
  end

  def self.matching_variants(product, query)
    variants = product.fetch('variants')
    return variants if query.match?(%r{\Ahttps?://}i)

    terms = variant_terms(product, query)
    exact_skus = variants.filter_map { |variant| variant['sku']&.downcase }.intersection(terms)
    variants.select { |variant| variant_matches?(variant, terms, exact_skus) }
  end

  def self.variant_terms(product, query)
    product_values = [product['title'], product['product_type'], product['url'], *product['tags'], *product['collections'].pluck('title')]
    query.downcase.split.reject do |term|
      matches_term?(product_values, term) && product['variants'].none? { |variant| matches_term?(variant_values(variant), term) }
    end
  end

  def self.variant_matches?(variant, terms, exact_skus)
    terms.all? do |term|
      exact_skus.include?(term) ? variant['sku']&.casecmp?(term) : matches_term?(variant_values(variant), term)
    end
  end

  def self.variant_values(variant)
    [variant['title'], variant['sku'], *variant['options'].pluck('value')]
  end

  def self.matches_term?(values, term)
    values.compact.any? do |value|
      text = value.downcase
      term.length > 2 ? text.include?(term) : text.match?(/(?<![\p{L}\p{N}])#{Regexp.escape(term)}(?![\p{L}\p{N}])/)
    end
  end

  def self.search_text(product)
    variants = product['variants'].map { |variant| [variant['title'], variant['sku'], variant['options'].pluck('value')] }
    [product['title'], product['url'], product['product_type'], product['tags'],
     product['collections'].pluck('title'), variants].flatten.compact.join(' ')
  end
end
