class Shopify::RetentionJob < ApplicationJob
  queue_as :low

  def perform
    ShopifyInstallationIntent.where(expires_at: ..Time.current).delete_all
    ShopifyWebhookReceipt.where(topic: Shopify::WebhookProcessing::NOTICE_TOPICS).where(created_at: ..24.hours.ago)
                         .where(processed_at: nil).update_all(payload: nil, processed_at: Time.current, outcome: 'expired')
    ShopifyWebhookReceipt.where(created_at: ..30.days.ago).where.not(processed_at: nil).delete_all
  end
end
