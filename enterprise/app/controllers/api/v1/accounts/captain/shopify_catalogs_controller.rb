class Api::V1::Accounts::Captain::ShopifyCatalogsController < Api::V1::Accounts::BaseController
  before_action :set_assistant
  before_action :ensure_feature

  rescue_from Shopify::Catalog::Client::Error, with: :render_provider_error

  def show
    render json: settings_payload
  end

  def update
    unless [true, false].include?(params[:enabled]) && %w[live synced].include?(params[:source])
      render json: { error: 'invalid_catalog_settings' }, status: :unprocessable_entity
      return
    end

    @assistant.with_lock do
      @assistant.update!(config: @assistant.config.merge('shopify_catalog' => params.permit(:enabled, :source).to_h))
    end
    render json: settings_payload
  end

  def search
    query = params[:query]
    unless query.is_a?(String) && query.strip.present? && query.length <= Shopify::Catalog::Search::MAX_QUERY_LENGTH
      render json: { error: 'invalid_query' }, status: :unprocessable_entity
      return
    end

    render json: Shopify::Catalog::Search.new(access: access, source: source).perform(query: query)
  end

  def sync
    Shopify::Catalog::Synchronization.enqueue(access: access)
    render json: settings_payload, status: :accepted
  end

  private

  def set_assistant
    @assistant = Captain::Assistant.for_account(Current.account.id).find(params[:assistant_id])
    authorize @assistant, :update?
  end

  def ensure_feature
    render json: { error: 'feature_unavailable' }, status: :forbidden unless access.allowed?
  end

  def access
    @access ||= Shopify::Catalog::Access.new(account: Current.account)
  end

  def source
    @assistant.config.fetch('shopify_catalog', {}).fetch('source', 'live')
  end

  def settings_payload
    catalog = access.catalog
    {
      enabled: @assistant.config.dig('shopify_catalog', 'enabled') == true, source: source,
      connected: access.connected?, reconnect_required: access.reconnect_required?, shop_domain: access.hook&.reference_id,
      last_synced_at: catalog&.last_synced_at&.iso8601, product_count: catalog&.product_count || 0,
      sync_status: catalog&.sync_status || 'idle', error: catalog&.error
    }
  end

  def render_provider_error
    render json: { error: 'catalog_unavailable' }, status: :service_unavailable
  end
end
