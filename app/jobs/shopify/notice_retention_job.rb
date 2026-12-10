class Shopify::NoticeRetentionJob < ApplicationJob
  queue_as :low
  self.enqueue_after_transaction_commit = true

  def perform(delivery_id = nil, export_id: nil)
    exports = Shopify::PrivacyExport.where(expires_at: ..Time.current)
    exports = exports.where(id: export_id) if export_id
    exports.delete_all unless delivery_id
    deliveries = Shopify::NoticeDelivery.all
    deliveries = deliveries.where(id: delivery_id) if delivery_id
    return if export_id

    deliveries.where(occurred_at: ...24.hours.ago, status: %w[queued prepared]).find_each do |delivery|
      delivery.hook.with_lock do
        delivery.update!(data: nil, status: 'skipped', reason: 'expired')
        delivery.message&.update!(status: :failed, external_error: 'Shopify: expired')
      end
    end
    deliveries.where(created_at: ...30.days.ago).find_each do |delivery|
      delivery.hook.with_lock do
        delivery.message&.destroy!
        delivery.destroy!
      end
    end
  end
end
