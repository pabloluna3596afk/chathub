class Shopify::WebhookProcessingJob < ApplicationJob
  queue_as :default
  self.enqueue_after_transaction_commit = true

  retry_on Shopify::OrderLookup::ProviderError, wait: :polynomially_longer, attempts: 5 do |job|
    receipt = ShopifyWebhookReceipt.find_by(id: job.arguments.first)
    next unless receipt

    receipt.with_lock do
      receipt.update!(processed_at: Time.current, outcome: 'omitted_order_lookup_failed', payload: nil) unless receipt.processed_at
    end
  end

  def perform(receipt_id)
    receipt = ShopifyWebhookReceipt.find_by(id: receipt_id)
    return unless receipt

    Shopify::WebhookProcessing.new(receipt: receipt).perform
  end
end
