class Conversations::ProactiveAlertsSchedulerJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    enabled_inboxes = Inbox.where('proactive_alerts @> ?', { enabled: true }.to_json)
    Account.active.where(id: enabled_inboxes.select(:account_id)).find_each do |account|
      Conversations::ProactiveAlertsJob.perform_later(account.id)
    end
  end
end
