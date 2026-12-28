class InternalTasks::UpdateService
  def initialize(task:)
    @task = task
  end

  def perform(attributes)
    @task.with_lock do
      if attributes.fetch(:status, @task.status) == 'blocked' && (attributes[:status] == 'blocked' || attributes.key?(:blocked_reason)) &&
         attributes.fetch(:blocked_reason, @task.blocked_reason).blank?
        @task.errors.add(:blocked_reason, :blank)
        raise ActiveRecord::RecordInvalid, @task
      end
      @task.update!(attributes)
    end
    @task
  end

  def undo(completion_event_id:)
    @task.with_lock do
      event = @task.events.where(event_type: %w[completed cancelled status_changed]).order(id: :desc).first
      previous_status = event&.metadata&.fetch('from', nil)
      unless @task.status == 'completed' && event&.id == completion_event_id && (InternalTask::STATUSES - ['completed']).include?(previous_status)
        raise ActiveRecord::StaleObjectError.new(@task, 'undo')
      end

      @task.update!(status: event.metadata.fetch('from'))
    end
    @task
  end
end
