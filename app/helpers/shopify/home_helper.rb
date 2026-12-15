module Shopify::HomeHelper
  def shopify_home_navigation_path(page:, locale: I18n.locale)
    context = request.query_parameters.slice('shop', 'host', 'embedded').merge('locale' => locale)
    return shopify_home_path(params: context) if page == 'home'

    shopify_home_section_path(page: page, params: context)
  end
end
