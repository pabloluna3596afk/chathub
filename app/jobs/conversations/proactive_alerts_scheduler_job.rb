class Conversations::ProactiveAlertsSchedulerJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.active.where('settings @> ?', { proactive_alerts: { enabled: true } }.to_json).find_each do |account|
      Conversations::ProactiveAlertsJob.perform_later(account.id)
    end
  end
end
