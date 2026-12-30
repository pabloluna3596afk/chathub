class Api::V1::Accounts::PipelineStagesController < Api::V1::Accounts::BaseController
  include SalesPipelineFeatureEnabled
  include Opportunities::RequestValidation

  before_action :validate_opportunity_resource_id, only: [:update, :destroy]
  before_action :validate_catalog_parameters, only: [:create, :update, :reorder]
  before_action :validate_destroy_parameters, only: :destroy
  before_action :fetch_stage, only: [:update, :destroy]

  def index
    render json: stages_payload(Current.account.pipeline_stages.ordered)
  end

  def create
    Current.account.with_lock do
      @stage = Current.account.pipeline_stages.create!(permitted_params.merge(position: next_open_position))
    end
    render json: stage_json(@stage), status: :created
  end

  def update
    Current.account.with_lock { @stage.update!(permitted_params) }
    render json: stage_json(@stage)
  end

  def destroy
    return render_system_stage if @stage.system_key.present?

    Pipelines::StageDestroyService.new(stage: @stage, move_to_stage_id: params[:move_to_stage_id], user: Current.user).perform
    head :ok
  rescue ArgumentError => e
    render_destroy_error(e)
  end

  def reorder
    stages = Current.account.with_lock { reordered_stages }
    return render_invalid_ids unless stages

    render json: stages_payload(Current.account.pipeline_stages.ordered)
  end

  private

  def fetch_stage
    @stage = Current.account.pipeline_stages.find(params[:id])
  end

  def valid_reorder_ids?(ids)
    return false unless ids.is_a?(Array) && ids.all? { |id| id.is_a?(Integer) && id.positive? }

    current_ids = Current.account.pipeline_stages.where(kind: 'open').order(:position, :id).pluck(:id)
    ids.uniq.size == ids.size && ids.sort == current_ids.sort
  end

  def reordered_stages
    ids = params[:ids]
    return unless valid_reorder_ids?(ids)

    ids.each_with_index { |id, index| Current.account.pipeline_stages.find(id).update!(position: index) }
    true
  end

  def next_open_position
    Current.account.pipeline_stages.where(kind: 'open').maximum(:position).to_i + 1
  end

  def validate_destroy_parameters
    value = params[:move_to_stage_id]
    return if value.nil? || (value.is_a?(String) && value.match?(/\A[1-9]\d*\z/))

    render json: { error: 'Invalid move_to_stage_id' }, status: :unprocessable_entity
  end

  def permitted_params
    params.permit(:name, :color, :stale_after_days)
  end

  def catalog_parameter_types
    { name: String, color: String, stale_after_days: Integer }
  end

  def stage_json(stage)
    stage.as_json(only: [:id, :name, :kind, :color, :position, :stale_after_days, :system_key])
         .merge('opportunities_count' => visible_opportunities.where(pipeline_stage_id: stage.id).count)
  end

  def stages_payload(stages)
    counts = visible_opportunities.group(:pipeline_stage_id).count
    stages.map do |stage|
      stage.as_json(only: [:id, :name, :kind, :color, :position, :stale_after_days, :system_key])
           .merge('opportunities_count' => counts.fetch(stage.id, 0))
    end
  end

  def render_system_stage
    render json: { error: 'system_stage' }, status: :unprocessable_entity
  end

  def render_invalid_ids
    render json: { error: 'Invalid ids' }, status: :unprocessable_entity
  end

  def render_destroy_error(error)
    body = { error: error.message }
    body[:opportunities_count] = error.opportunities_count if error.respond_to?(:opportunities_count)
    render json: body, status: :unprocessable_entity
  end
end
