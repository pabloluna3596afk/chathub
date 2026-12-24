class Api::V1::Accounts::OpportunityLostReasonsController < Api::V1::Accounts::BaseController
  include SalesPipelineFeatureEnabled
  include Opportunities::RequestValidation

  before_action :validate_opportunity_resource_id, only: [:update, :destroy]
  before_action :validate_catalog_parameters, only: [:create, :update]
  before_action :fetch_reason, only: [:update, :destroy]

  def index
    return invalid_include_archived if params.key?(:include_archived) && %w[true false].exclude?(params[:include_archived])

    reasons = Current.account.opportunity_lost_reasons.ordered
    reasons = reasons.active unless params[:include_archived] == 'true'
    render json: reasons.as_json(only: [:id, :name, :position], methods: :archived)
  end

  def create
    Current.account.with_lock do
      reasons = Current.account.opportunity_lost_reasons
      attributes = params.permit(:name).merge(position: reasons.maximum(:position).to_i + 1, archived_at: nil)
      # An archived reason keeps its name, so adding it again brings it back.
      @reason = reasons.where.not(archived_at: nil).find_by('LOWER(name) = LOWER(?)', params[:name].to_s) || reasons.new
      @reason.update!(attributes)
    end
    render json: @reason.as_json(only: [:id, :name, :position], methods: :archived), status: :created
  end

  def update
    Current.account.with_lock { @reason.update!(params.permit(:name)) }
    render json: @reason.as_json(only: [:id, :name, :position], methods: :archived)
  end

  # Always archived: a sale can be closed with this reason at the same moment, and its history needs it.
  def destroy
    @reason.update!(archived_at: Time.current)
    head :ok
  end

  private

  def fetch_reason
    @reason = Current.account.opportunity_lost_reasons.find(params[:id])
  end

  def catalog_parameter_types
    { name: String }
  end

  def invalid_include_archived
    render json: { error: 'Invalid include_archived' }, status: :unprocessable_entity
  end
end
