class Opportunities::StaleAlertsJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find_by(id: account_id)
    return unless account&.active? && account.feature_enabled?('sales_pipeline')

    account.opportunities.stale_alert_due.find_each do |opportunity|
      Opportunities::StaleAlertService.new(opportunity: opportunity).perform
    end
  end
end
