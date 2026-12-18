class Api::V1::Accounts::Articles::BulkActionsController < Api::V1::Accounts::BaseController
  FILTER_KEYS = %w[locale query category_slug status author_id].freeze

  before_action :portal
  before_action :check_authorization
  before_action :validate_selection, only: [:update_status, :update_category, :delete_articles]
  before_action :set_articles, only: [:update_status, :update_category, :delete_articles]

  def translate
    head :not_implemented
  end

  def update_status
    return render_could_not_create_error(I18n.t('portals.articles.no_articles_found')) if @articles.none?
    return render_could_not_create_error(I18n.t('portals.articles.invalid_status')) unless Article.statuses.key?(params[:status])

    perform_bulk_action('update_status', params[:status])
  end

  def update_category
    return render_could_not_create_error(I18n.t('portals.articles.no_articles_found')) if @articles.none?
    return render_could_not_create_error(I18n.t('portals.articles.category_not_found')) unless category_valid?

    perform_bulk_action('update_category', params[:category_id])
  end

  def delete_articles
    return render_could_not_create_error(I18n.t('portals.articles.no_articles_found')) if @articles.none?

    perform_bulk_action('delete')
  end

  private

  def portal
    @portal = Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(Article, :create?)
  end

  def set_articles
    @articles = select_all? ? @portal.articles.search(article_filters) : @portal.articles.where(id: params[:ids])
  end

  def select_all?
    params[:select_all] == true
  end

  def validate_selection
    valid_boolean = !params.key?(:select_all) || [true, false].include?(params[:select_all])
    return if valid_boolean && valid_filters? && valid_ids?

    render_could_not_create_error(I18n.t('errors.messages.invalid'))
  end

  def valid_filters?
    return false if !select_all? && params.key?(:filters)
    return true unless select_all? && params.key?(:filters)

    filters = params[:filters]
    return false unless filters.is_a?(ActionController::Parameters) && (filters.keys - FILTER_KEYS).empty?

    filters.each_pair.all? { |key, value| valid_filter?(key, value) }
  end

  def valid_ids?
    return !params.key?(:ids) if select_all?

    params[:ids].is_a?(Array) && params[:ids].all? { |id| id.is_a?(Integer) && id.positive? }
  end

  def valid_filter?(key, value)
    case key
    when 'status' then value.is_a?(Integer) && Article.statuses.value?(value)
    when 'author_id' then value.is_a?(Integer) && value.positive?
    else value.is_a?(String)
    end
  end

  def article_filters
    params.permit(filters: FILTER_KEYS).to_h.fetch(:filters, {})
  end

  def perform_bulk_action(action, value = nil)
    if select_all?
      Articles::BulkActionJob.perform_later(@portal, Current.user, @articles.ids, action, value)
      head :accepted
    else
      ActiveRecord::Base.transaction do
        Articles::BulkActionService.new(articles: @articles, action: action, value: value).perform
      end
      head :ok
    end
  rescue ActiveRecord::RecordInvalid => e
    render_could_not_create_error(e.message)
  end

  def category_valid?
    params[:category_id].is_a?(Integer) && @portal.categories.exists?(id: params[:category_id])
  end
end
Api::V1::Accounts::Articles::BulkActionsController.prepend_mod_with('Api::V1::Accounts::Articles::BulkActionsController')
