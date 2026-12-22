class Conversations::ProactiveAlertsJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find(account_id)
    settings = account.proactive_alert_settings
    now = Time.current.in_time_zone(Reports::PanelDateRange.timezone(account))
    return unless account.active? && settings['enabled'] && settings['working_days'].include?(now.wday)
    return unless now.hour >= settings['start_hour'] && now.hour < settings['end_hour']

    account.conversations.open.where(assignee_agent_bot_id: nil).where.not(waiting_since: nil).find_each do |conversation|
      Conversations::ProactiveAlertService.new(conversation, settings: settings, now: now).perform
    end
  end
end
