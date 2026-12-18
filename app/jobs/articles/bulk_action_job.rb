class Articles::BulkActionJob < ApplicationJob
  queue_as :medium

  def perform(portal, user, article_ids, action, value)
    previous_user = Current.user
    Current.user = user
    result = Articles::BulkActionService.new(
      articles: portal.articles.where(id: article_ids), action: action, value: value, skip_invalid: true
    ).perform

    notify_user(portal, user, status: 'completed', processed_count: result[:processed], skipped_count: result[:skipped])
  rescue StandardError
    notify_user(portal, user, status: 'failed')
    raise
  ensure
    Current.user = previous_user
  end

  private

  def notify_user(portal, user, **result)
    payload = { account_id: portal.account_id, portal_id: portal.id, **result }
    ActionCableBroadcastJob.perform_later([user.pubsub_token], 'article.bulk_action_completed', payload)
  end
end
