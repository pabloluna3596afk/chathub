class Shopify::PrepareNoticeJob < ApplicationJob
  queue_as :default
  self.enqueue_after_transaction_commit = true

  def perform(delivery_id)
    delivery = Shopify::NoticeDelivery.find_by(id: delivery_id)
    return unless delivery

    delivery.hook.with_lock do
      delivery.reload
      return unless delivery.status == 'queued' && delivery.message_id.nil?

      Shopify::NoticePreparation.new(delivery).perform
    end
  end
end
