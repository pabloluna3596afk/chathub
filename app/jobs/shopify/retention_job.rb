class Shopify::RetentionJob < ApplicationJob
  queue_as :low
  self.enqueue_after_transaction_commit = true

  def perform
    ShopifyInstallationIntent.where(expires_at: ..Time.current).delete_all
    ShopifyWebhookReceipt.where(topic: Shopify::WebhookProcessing::NOTICE_TOPICS).where(created_at: ..24.hours.ago)
                         .where(processed_at: nil).find_each do |receipt|
      receipt.update!(payload: nil, processed_at: Time.current, outcome: 'expired')
    end
    ShopifyWebhookReceipt.where(created_at: ..30.days.ago).where.not(processed_at: nil).delete_all
  end
end
