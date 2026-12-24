class Opportunities::StaleAlertsSchedulerJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.active.where(id: PipelineStage.where.not(stale_after_days: nil).select(:account_id)).find_each do |account|
      Opportunities::StaleAlertsJob.perform_later(account.id) if account.feature_enabled?('sales_pipeline')
    end
  end
end
