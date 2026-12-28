module ActionCableTaskEvents
  include Events::Types

  def internal_task_created(event)
    internal_task, account = extract_internal_task_and_account(event)
    return unless account.feature_enabled?('internal_tasks')

    internal_task = load_internal_task_for_broadcast(internal_task.id)
    tokens = InternalTasks::Recipients.for_task(internal_task).map(&:pubsub_token)

    broadcast(account, tokens, INTERNAL_TASK_CREATED, { internal_task: internal_task.push_event_data })
  end

  def internal_task_updated(event)
    internal_task, account = extract_internal_task_and_account(event)
    return unless account.feature_enabled?('internal_tasks')

    internal_task = load_internal_task_for_broadcast(internal_task.id, include_events: true)
    tokens = InternalTasks::Recipients.for_task(internal_task).map(&:pubsub_token)

    previous = event.data[:previous_assignment]&.symbolize_keys
    if previous
      previous_tokens = InternalTasks::Recipients.for_task(internal_task, **previous).map(&:pubsub_token)
      removed_tokens = previous_tokens - tokens
      broadcast(account, removed_tokens, INTERNAL_TASK_REMOVED, { task_id: internal_task.id }) if removed_tokens.any?
    end

    broadcast(account, tokens, INTERNAL_TASK_UPDATED, { internal_task: internal_task.push_event_data(include_events: true) })
  end

  private

  def load_internal_task_for_broadcast(task_id, include_events: false)
    includes = [:created_by, :assigned_to, :team, :task_template, { conversation: :contact }]
    includes << { events: :user } if include_events
    InternalTask.includes(includes).find(task_id)
  end
end
