class InternalTasks::DueNotificationsJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    InternalTask.open.where(due_notification_at: ..Time.current).find_each do |task|
      task.with_lock do
        next unless task.open? && task.due_notification_at && task.due_notification_at <= Time.current
        next unless task.account.feature_enabled?('internal_tasks')

        recipients(task).each do |user|
          NotificationBuilder.new(
            notification_type: 'internal_task_due', user: user, account: task.account,
            primary_actor: task.conversation, secondary_actor: task,
            meta: { task_id: task.id, title: task.title, due_at: task.due_at.to_i }
          ).perform
        end
        task.update!(due_notification_at: nil)
      end
    end
  end

  private

  def recipients(task)
    ids = if task.assigned_to_id
            [task.assigned_to_id]
          elsif task.team
            task.team.members.pluck(:id)
          else
            []
          end
    return [] if ids.empty?

    InternalTasks::Recipients.for_task(task).select { |user| ids.include?(user.id) }
  end
end
