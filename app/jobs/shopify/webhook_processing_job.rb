class Shopify::WebhookProcessingJob < ApplicationJob
  queue_as :default

  def perform(receipt_id)
    receipt = ShopifyWebhookReceipt.find_by(id: receipt_id)
    return unless receipt

    Shopify::WebhookProcessing.new(receipt: receipt).perform
  end
end
