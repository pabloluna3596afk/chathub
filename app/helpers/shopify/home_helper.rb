module Shopify::HomeHelper
  def shopify_home_navigation_path(page:, locale: I18n.locale)
    context = request.query_parameters.slice('shop', 'host', 'embedded')
    shopify_home_path(params: context.merge('page' => page, 'locale' => locale))
  end
end
