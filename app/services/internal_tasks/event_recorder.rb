class InternalTasks::EventRecorder
  def initialize(task:, user:, changes:)
    @task = task
    @user = user
    @changes = changes
  end

  def perform
    return unless @user

    record_status if @changes.key?('status')
    record('claimed', {}) if @changes.key?('claimed_at') && @task.claimed_at.present?
    record_assignment
    record('metadata_updated', @task.metadata) if @changes.key?('metadata')
    record_details
  end

  private

  def record_assignment
    { 'assigned_to_id' => 'assigned', 'team_id' => 'team_changed' }.each do |field, event|
      next unless @changes.key?(field)

      record(event, { from: @changes.fetch(field).first, to: @task.public_send(field) })
    end
  end

  def record_status
    event = %w[completed cancelled].include?(@task.status) ? @task.status : 'status_changed'
    record(event, { from: @changes.fetch('status').first, to: @task.status, reason: @task.blocked_reason })
  end

  def record_details
    details = @changes.slice('title', 'description', 'priority', 'due_at', 'blocked_reason')
    details.delete('blocked_reason') if @changes.key?('status')
    record('details_updated', { changes: details }) if details.present?
  end

  def record(event, metadata)
    InternalTaskEvent.record!(task: @task, user: @user, event_type: event, metadata: metadata)
  end
end
