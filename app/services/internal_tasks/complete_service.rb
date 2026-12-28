class InternalTasks::CompleteService
  pattr_initialize [:task!, :user!]

  def perform(metadata: {}, comment: nil)
    task.with_lock do
      merged_metadata = task.metadata.merge(metadata.stringify_keys)
      task.update!(status: 'completed', metadata: merged_metadata)
      InternalTaskEvent.record!(task: task, user: user, event_type: 'comment', metadata: { comment: comment }) if comment.present?
    end
    task
  end
end
