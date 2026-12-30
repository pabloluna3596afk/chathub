class Api::V1::Accounts::OpportunitiesController < Api::V1::Accounts::BaseController
  include SalesPipelineFeatureEnabled
  include Opportunities::RequestValidation

  wrap_parameters format: []
  ASSOCIATIONS = [:pipeline_stage, { contact: { avatar_attachment: :blob } },
                  { assignee: { avatar_attachment: :blob } }, :conversation, :inbox, :lost_reason].freeze

  before_action :validate_opportunity_parameters, only: [:create, :update, :move, :win, :lose, :reopen]
  before_action :validate_opportunity_resource_id, only: [:show, :update, :destroy, :move, :win, :lose, :reopen]
  before_action :validate_filters, only: [:index, :board]
  before_action :set_opportunity, only: [:show, :update, :destroy, :move, :win, :lose, :reopen]

  def index
    visible = opportunities_with_associations
    scope = filter(visible)
    page = params[:page].presence || 1
    result = ordered(scope).page(page).per(25)
    render json: { payload: result.map { |item| opportunity_json(item) },
                   meta: { count: scope.count, total_count: visible.count, current_page: result.current_page } }
  end

  def board
    visible = visible_opportunities
    payload = Opportunities::BoardLoader.new(account: Current.account, visible: visible, scope: filter(visible),
                                             sort: params[:sort] || 'recent_movement').perform
    render json: { stages: payload }
  end

  def show
    messages = Opportunities::BoardMessageLoader.load(account: Current.account, conversation_ids: [@opportunity.conversation_id])
    inbox = @opportunity.conversation&.inbox
    render json: opportunity_json(@opportunity).merge(stage_changes: stage_changes_payload,
                                                      last_message: messages[@opportunity.conversation_id],
                                                      inbox: inbox && { name: inbox.name, channel_type: inbox.channel_type })
  end

  def create
    contact = Current.account.contacts.find(params[:contact_id])
    conversation = requested_conversation
    attributes = assign_requested_assignee(opportunity_params.slice(:pipeline_stage_id, :amount), conversation&.inbox_id)
    return if performed?

    attributes[:conversation] = conversation if conversation
    @opportunity = Opportunities::CreateService.new(account: Current.account, contact: contact, user: Current.user,
                                                    attributes: attributes).perform
    render json: opportunity_json(@opportunity), status: :created
  rescue CustomExceptions::OpenOpportunityExists => e
    render_open_conflict(e)
  end

  def update
    attributes = assign_requested_assignee(opportunity_params.slice(:amount), @opportunity.inbox_id)
    return if performed?

    @opportunity.update!(attributes)
    opportunity = @opportunity
    account = Current.account
    ActiveRecord.after_all_transactions_commit do
      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.zone.now,
                                              opportunity: opportunity, account: account)
    end
    render json: opportunity_json(@opportunity.reload)
  end

  def move
    reason = params.key?(:reason) ? params[:reason] : 'manual'
    move_to(stage_id: params[:pipeline_stage_id], reason: reason)
  end

  def win
    stage = Current.account.pipeline_stages.find_by!(system_key: 'won')
    move_to(stage_id: stage.id, reason: 'won', attributes: opportunity_params.slice(:amount))
  end

  def lose
    reason = Current.account.opportunity_lost_reasons.active.find(params[:lost_reason_id])
    lost_stage = Current.account.pipeline_stages.find_by!(system_key: 'lost')
    move_to(stage_id: lost_stage.id, reason: 'lost', attributes: { lost_reason: reason, lost_note: params[:lost_note] })
  end

  def reopen
    stage = reopen_stage
    move_to(stage_id: stage.id, reason: 'reopened')
  rescue CustomExceptions::OpenOpportunityExists => e
    render_open_conflict(e)
  end

  def destroy
    @opportunity.destroy!
    head :ok
  end

  private

  def set_opportunity
    @opportunity = visible_opportunities.includes(:pipeline_stage, :contact, :assignee, :conversation, :lost_reason).find(params[:id])
  end

  def authorize_sales_pipeline
    return if policy(:opportunity).public_send("#{action_name}?")

    render json: { error: 'You are not authorized to do this action' }, status: :forbidden
  end

  def opportunity_params
    params.permit(:contact_id, :conversation_display_id, :pipeline_stage_id, :assignee_id, :amount,
                  :lost_reason_id, :lost_note, :reason)
  end

  def requested_assignee
    membership = Current.account.account_users.find_by!(user_id: params[:assignee_id])
    membership.user
  end

  def assign_requested_assignee(attributes, inbox_id)
    return attributes unless params.key?(:assignee_id)

    attributes[:assignee] = params[:assignee_id].nil? ? nil : requested_assignee
    render_assignee_without_access unless assignable?(attributes[:assignee], inbox_id)
    attributes
  end

  def assignable?(user, inbox_id)
    return true if user.nil? || inbox_id.nil?

    inbox = Current.account.inboxes.find_by(id: inbox_id)
    (inbox ? inbox.assignable_agents : Current.account.administrators).include?(user)
  end

  def requested_conversation
    display_id = opportunity_params[:conversation_display_id]
    return unless display_id

    policy_scope(Current.account.conversations).find_by!(display_id: display_id)
  end

  def reopen_stage
    return Current.account.pipeline_stages.where(kind: 'open').find(params[:pipeline_stage_id]) if params[:pipeline_stage_id]

    previous_open_stage || Current.account.pipeline_stages.find_by!(system_key: 'new')
  end

  def previous_open_stage
    changes = @opportunity.stage_changes.joins(:to_stage).where(pipeline_stages: { kind: 'open' })
    changes.order(created_at: :desc, id: :desc).first&.to_stage
  end

  def filter(scope)
    { status: :status, pipeline_stage_id: :stage_id, inbox_id: :inbox_id, source: :source,
      contact_id: :contact_id }.each do |column, key|
      scope = scope.where(column => params[key]) if params[key].present?
    end
    scope = filter_assignee(scope) if params.key?(:assignee_id)
    filter_query(scope)
  end

  def filter_assignee(scope)
    ids = Array.wrap(params[:assignee_id]).map { |id| id == '0' ? nil : id }
    scope.where(assignee_id: ids)
  end

  def filter_query(scope)
    return scope if params[:q].blank?

    term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q])}%"
    scope.joins(:contact).where('contacts.name ILIKE :term OR contacts.phone_number ILIKE :term', term: term)
  end

  def opportunities_with_associations
    visible_opportunities.includes(*ASSOCIATIONS)
  end

  def opportunity_json(item)
    OpportunitySerializer.new(item).as_json
  end

  def ordered(scope)
    scope.ordered_for_pipeline(params[:sort] || 'recent_movement')
  end

  def stage_changes_payload
    @opportunity.stage_changes.includes(:user).order(created_at: :desc).limit(20).map do |change|
      { id: change.id, from_stage_name: change.from_stage_name, to_stage_name: change.to_stage_name,
        actor_type: change.actor_type, actor_name: change.user&.name, reason: change.reason,
        created_at: change.created_at.to_i }
    end
  end

  def move_to(stage_id:, reason:, attributes: {})
    stage = Current.account.pipeline_stages.find(stage_id)
    @opportunity = Opportunities::MoveService.new(opportunity: @opportunity, stage: stage, user: Current.user,
                                                  reason: reason, attributes: attributes).perform
    render json: opportunity_json(@opportunity.reload).merge(stage_changes: stage_changes_payload)
  rescue CustomExceptions::OpenOpportunityExists => e
    render_open_conflict(e)
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def render_assignee_without_access
    render json: { error: 'assignee_without_inbox_access' }, status: :unprocessable_entity
  end

  def render_open_conflict(error)
    unless visible_opportunities.exists?(id: error.opportunity_id)
      return render json: { error: 'open_opportunity_restricted' }, status: :unprocessable_entity
    end

    render json: { error: 'open_opportunity_exists', opportunity_id: error.opportunity_id }, status: :unprocessable_entity
  end
end
