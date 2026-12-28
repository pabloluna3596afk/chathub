class InternalTasks::StartService
  pattr_initialize [:task!, :user!]

  def perform
    task.with_lock do
      task.update!(status: 'in_progress', started_at: task.started_at || Time.current, assigned_to: task.assigned_to || user)
    end
    task
  end
end
