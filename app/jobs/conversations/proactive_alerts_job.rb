class Conversations::ProactiveAlertsJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find(account_id)
    return unless account.active?

    enabled_inboxes = account.inboxes.where('proactive_alerts @> ?', { enabled: true }.to_json)
    account.conversations.open.where(inbox_id: enabled_inboxes.select(:id), assignee_agent_bot_id: nil)
           .where.not(waiting_since: nil).find_each do |conversation|
      Conversations::ProactiveAlertService.new(conversation).perform
    end
  end
end
