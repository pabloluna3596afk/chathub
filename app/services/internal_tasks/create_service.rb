class InternalTasks::CreateService
  pattr_initialize [:conversation!, :user!, :params!]

  def perform
    existing = conversation.internal_tasks.find_by(request_id: params[:request_id]) if params[:request_id].present?
    return existing if existing

    template = find_template
    conversation.internal_tasks.create!(task_attributes(template))
  rescue ActiveRecord::RecordNotUnique
    raise if params[:request_id].blank?

    conversation.internal_tasks.find_by!(request_id: params[:request_id])
  end

  private

  def task_attributes(template)
    params.slice(:description, :assigned_to_id, :depends_on_task_id, :source_message_id, :request_id).merge(
      account_id: conversation.account_id,
      created_by: user, task_template: template,
      title: params[:title].presence || template&.title || 'Task',
      metadata: params[:metadata] || {},
      team_id: params.key?(:team_id) ? params[:team_id] : template&.default_team_id,
      status: 'pending', priority: resolve_priority(template), due_at: resolve_due_at(template)
    )
  end

  def find_template
    return if params[:task_template_id].blank?

    conversation.account.task_templates.active.find(params[:task_template_id])
  end

  def resolve_priority(template)
    priority = params[:priority].presence || template&.default_priority || 'normal'
    boost_from_conversation(priority)
  end

  def boost_from_conversation(priority)
    return priority unless InternalTask::PRIORITIES.include?(priority)

    conv_priority = conversation.priority
    boosted = priority

    if conv_priority.in?(%w[high urgent])
      rank = { 'normal' => 0, 'high' => 1, 'urgent' => 2 }
      conv_mapped = conv_priority == 'urgent' ? 'urgent' : 'high'
      boosted = rank[boosted] >= rank[conv_mapped] ? boosted : conv_mapped
    end

    return 'urgent' if conversation.label_list.include?('cliente_vip')

    boosted
  end

  def resolve_due_at(template)
    return Time.zone.parse(params[:due_at]) if params[:due_at].present?
    return unless template&.default_due_offset_hours

    template.default_due_offset_hours.hours.from_now
  end
end
