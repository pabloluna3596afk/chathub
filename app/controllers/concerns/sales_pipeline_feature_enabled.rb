module SalesPipelineFeatureEnabled
  extend ActiveSupport::Concern

  included do
    before_action :ensure_sales_pipeline_enabled
    before_action :authorize_sales_pipeline
  end

  private

  def ensure_sales_pipeline_enabled
    return if Current.account.feature_enabled?('sales_pipeline')

    render json: { error: 'Feature not enabled' }, status: :forbidden
  end

  # Every sale read by the API starts here, so counts and totals only add up what the person can see.
  def visible_opportunities
    policy_scope(Current.account.opportunities)
  end

  def authorize_sales_pipeline
    return if policy(:sales_pipeline).public_send("#{action_name}?")

    render json: { error: 'You are not authorized to do this action' }, status: :forbidden
  end

  def validate_catalog_parameters
    invalid = catalog_parameter_types.any? do |key, type|
      params.key?(key) && !params[key].is_a?(type) && !(key == :stale_after_days && params[key].nil?)
    end
    return unless invalid

    render json: { error: 'Invalid catalog parameters' }, status: :unprocessable_entity
  end
end
