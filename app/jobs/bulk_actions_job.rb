class BulkActionsJob < ApplicationJob
  queue_as :medium

  def perform(account:, params:, user:)
    Current.user = user
    Conversations::BulkUpdateService.new(account: account, user: user, params: params).perform
  ensure
    Current.reset
  end
end
