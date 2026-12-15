module Shopify::HomeHelper
  NOTICES_ENABLED = false

  def shopify_home_pages
    NOTICES_ENABLED ? %w[home notices privacy help] : %w[home privacy help]
  end

  def shopify_home_copy(section)
    copy = I18n.t("shopify.#{section}", locale: :en).deep_merge(I18n.t("shopify.#{section}"))
    return copy if NOTICES_ENABLED

    copy.deep_merge(I18n.t("shopify.submission.#{section}", default: I18n.t("shopify.submission.#{section}", locale: :en)))
  end

  def shopify_home_navigation_path(page:, locale: I18n.locale)
    context = request.query_parameters.slice('shop', 'host', 'embedded').merge('locale' => locale)
    return shopify_home_path(params: context) if page == 'home'

    shopify_home_section_path(page: page, params: context)
  end
end
