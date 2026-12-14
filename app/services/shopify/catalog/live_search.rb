class Shopify::Catalog::LiveSearch
  MAX_PAGES = 3
  MAX_COST = 1000

  def initialize(hook:)
    @client = Shopify::Catalog::Client.new(hook: hook)
    @products = {}
    @pages = 0
    @cost = 0
  end

  def perform(query:)
    @query = query
    loop do
      page = @client.page(query: query, after: @cursor)
      merge_products(page.fetch(:products))
      @pages += 1
      @cost += page.fetch(:cost)
      @cursor = page.fetch(:cursor)
      @reason = stop_reason(page) if @cursor
      break unless @cursor && @reason.nil?
    end
    result
  rescue Shopify::Catalog::Client::Throttled
    raise if @pages.zero?

    @reason = 'throttled'
    result
  end

  private

  def merge_products(products)
    products.each do |product|
      previous = @products[product.fetch('id')]
      variants = Array(previous&.fetch('variants')) + product.fetch('variants')
      @products[product.fetch('id')] = product.merge('variants' => variants.uniq { |variant| variant.fetch('id') })
    end
  end

  def stop_reason(page)
    matches = Shopify::Catalog::ProductSerializer.matching(@products.values, query: @query)
    return 'result_limit' if matches.size > Shopify::Catalog::ProductSerializer::PRODUCT_LIMIT
    return 'page_budget' if @pages >= MAX_PAGES
    return 'cost_budget' if @cost + page.fetch(:next_cost) > MAX_COST
    return 'throttled' if page.fetch(:delay).positive?

    nil
  end

  def result
    data = Shopify::Catalog::ProductSerializer.search_result(@products.values, query: @query)
    reason = @reason || data[:incomplete_reason]
    data.merge(incomplete: reason.present?, incomplete_reason: reason)
  end
end
