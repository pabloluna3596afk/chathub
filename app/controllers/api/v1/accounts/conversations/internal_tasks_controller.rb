class Api::V1::Accounts::Conversations::InternalTasksController < Api::V1::Accounts::Conversations::BaseController
  include InternalTasksFeatureEnabled
  include InternalTaskParameters

  def index
    authorize InternalTask
    @internal_tasks = policy_scope(InternalTask)
                      .where(conversation_id: @conversation.id)
                      .open
                      .includes(:created_by, :assigned_to, :team, :task_template, source_message: :attachments)
                      .order(created_at: :desc)
  end

  def create
    authorize InternalTask
    @internal_task = InternalTasks::CreateService.new(
      conversation: @conversation,
      user: Current.user,
      params: task_attributes.except(:status, :blocked_reason)
    ).perform
  end
end
