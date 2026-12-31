class Api::V1::Accounts::InternalTasksController < Api::V1::Accounts::BaseController
  include InternalTasksFeatureEnabled
  include InternalTaskParameters

  rescue_from InternalTasks::AlreadyClaimedError, with: :render_already_claimed
  rescue_from ActiveRecord::StaleObjectError, with: :render_stale_task
  before_action :internal_task, except: [:index, :summary, :context, :create, :bulk]
  before_action :validate_query, only: [:index, :summary]

  def index
    authorize(InternalTask)
    tasks = query.perform.includes(:team, :task_template,
                                   { created_by: [:account_users, { avatar_attachment: :blob }] },
                                   { assigned_to: [:account_users, { avatar_attachment: :blob }] },
                                   conversation: { contact: { avatar_attachment: :blob } })
    tasks = query.ordered(tasks)
    if params[:page].present?
      response.set_header('X-Total-Count', tasks.count)
      tasks = tasks.page(params[:page]).per(100)
    else
      tasks = tasks.includes({ source_message: :attachments }, events: { user: [:account_users, { avatar_attachment: :blob }] })
    end
    @internal_tasks = tasks
  end

  def summary
    authorize InternalTask, :index?
    mine = query.my_open_summary
    render json: { counts: query.counts, groups: query.groups, timezone: account_timezone.tzinfo.name,
                   open_mine: mine[:total], mine_attention: mine.except(:total) }
  end

  def context
    authorize InternalTask, :create?
    conversation = context_conversation
    agents = InternalTasks::Recipients.eligible(conversation)
    ActiveRecord::Associations::Preloader.new(records: agents, associations: { avatar_attachment: :blob }).call
    teams = Current.account.teams.joins(:team_members).where(team_members: { user_id: agents.map(&:id) }).distinct.order(:name)
    render json: {
      conversation_id: conversation.display_id, inbox_id: conversation.inbox_id,
      contact: { id: conversation.contact_id, name: conversation.contact.name, thumbnail: conversation.contact.avatar_url },
      agents: agents.map { |agent| { id: agent.id, name: agent.name, thumbnail: agent.avatar_url } },
      teams: teams.as_json(only: [:id, :name, :icon, :icon_color])
    }
  end

  def show
    authorize @internal_task
  end

  def create
    authorize InternalTask
    @internal_task = InternalTasks::CreateService.new(
      conversation: context_conversation, user: Current.user, params: task_attributes.except(:status, :blocked_reason)
    ).perform
    render :show
  end

  def bulk
    authorize InternalTask, :index?
    validate_bulk
    ids = params[:ids]
    attributes = params[:operation] == 'assign' ? task_attributes.slice(:assigned_to_id, :team_id) : {}
    tasks = policy_scope(InternalTask).where(id: ids).index_by(&:id)
    results = ids.uniq.map { |id| bulk_result(id, tasks[id], attributes) }
    render json: { results: results }
  end

  def undo
    authorize @internal_task, :update?
    raise CustomExceptions::InternalTask.new(reason: :invalid_request) unless params[:completion_event_id].is_a?(Integer)

    InternalTasks::UpdateService.new(task: @internal_task).undo(completion_event_id: params[:completion_event_id])
    @internal_task.reload
    render :show
  end

  def update
    authorize @internal_task
    InternalTasks::UpdateService.new(task: @internal_task).perform(update_params)
    @internal_task.reload
    render :show
  end

  def destroy
    authorize @internal_task
    InternalTasks::UpdateService.new(task: @internal_task).perform(status: 'cancelled')
    head :ok
  end

  def claim
    authorize @internal_task, :claim?
    @internal_task = InternalTasks::ClaimService.new(task: @internal_task, user: Current.user).perform
    render :show
  end

  def start
    authorize @internal_task, :start?
    @internal_task = InternalTasks::StartService.new(task: @internal_task, user: Current.user).perform
    render :show
  end

  def complete
    authorize @internal_task, :complete?
    if params.key?(:metadata) && !params[:metadata].is_a?(ActionController::Parameters)
      return render json: { error: 'metadata must be an object' }, status: :unprocessable_entity
    end

    @internal_task = InternalTasks::CompleteService.new(
      task: @internal_task,
      user: Current.user
    ).perform(
      metadata: params.fetch(:metadata, {}).to_unsafe_h,
      comment: params[:comment]
    )
    render :show
  end

  def comment
    authorize @internal_task, :update?
    InternalTaskEvent.record!(
      task: @internal_task,
      user: Current.user,
      event_type: 'comment',
      metadata: { comment: params.require(:comment) }
    )
    @internal_task.reload
    render :show
  end

  private

  def render_stale_task
    render json: { error: I18n.t('internal_tasks.errors.stale') }, status: :conflict
  end

  def bulk_result(id, task, attributes)
    return { id: id, success: false, error: I18n.t('internal_tasks.errors.unavailable') } unless task

    authorize task, :update?
    if params[:operation] == 'complete'
      InternalTasks::CompleteService.new(task: task, user: Current.user).perform
    else
      InternalTasks::UpdateService.new(task: task).perform(attributes)
    end
    result = { id: id, success: true }
    result[:completion_event_id] = task.events.where(event_type: 'completed').order(:id).last&.id if params[:operation] == 'complete'
    result
  rescue Pundit::NotAuthorizedError
    { id: id, success: false, error: I18n.t('internal_tasks.errors.unavailable') }
  rescue ActiveRecord::RecordInvalid => e
    { id: id, success: false, error: e.record.errors.full_messages.to_sentence }
  end

  def context_conversation
    conversations = policy_scope(Conversation)
    return conversations.find_by!(display_id: params[:conversation_id]) if params[:conversation_id].present?

    contact = visible_contacts.find(params.require(:contact_id))
    conversation = conversations.where(contact_id: contact.id).order(created_at: :desc, id: :desc).first
    raise CustomExceptions::InternalTask.new(reason: :no_conversation) unless conversation

    conversation
  end

  def account_timezone
    Current.account.timezone
  end

  def query
    @query ||= InternalTasks::Query.new(scope: policy_scope(InternalTask), params: query_params, user: Current.user, timezone: account_timezone)
  end

  def query_params
    attributes = params.permit(:status, :priority, :team_id, :assigned_to, :unclaimed, :overdue, :q, :sort, :order).to_h
    attributes[:conversation_id] = conversation_id_filter if params[:conversation_id].present?
    attributes[:contact_id] = visible_contacts.find(params[:contact_id]).id if params[:contact_id].present?
    attributes.with_indifferent_access
  end

  def render_already_claimed(error)
    render json: {
      error: 'task_already_claimed',
      message: I18n.t('tasks.errors.already_claimed', default: 'Task already claimed by another user'),
      task_id: error.task.id
    }, status: :conflict
  end

  def internal_task
    @internal_task = policy_scope(InternalTask)
                     .includes(:created_by, :assigned_to, :team, :task_template,
                               :source_message, { events: :user }, conversation: :contact)
                     .find(params[:id])
  end

  def conversation_id_filter
    return if params[:conversation_id].blank?

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    conversation.id
  end

  def update_params
    task_attributes.slice(:title, :description, :status, :priority, :assigned_to_id, :team_id, :due_at, :blocked_reason, :metadata)
  end
end
