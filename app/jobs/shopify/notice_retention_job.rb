class Shopify::NoticeRetentionJob < ApplicationJob
  queue_as :low

  def perform
    Shopify::PrivacyExport.where(expires_at: ..Time.current).delete_all
    Shopify::NoticeDelivery.where(occurred_at: ...24.hours.ago).where.not(data: nil).find_each do |delivery|
      delivery.hook.with_lock do
        delivery.update!(data: nil, status: 'skipped', reason: 'expired') if %w[queued prepared].include?(delivery.status)
      end
    end
    Shopify::NoticeDelivery.where(created_at: ...30.days.ago).find_each do |delivery|
      delivery.hook.with_lock do
        delivery.message&.destroy!
        delivery.destroy!
      end
    end
  end
end
