class Shopify::NoticeDelivery < ApplicationRecord
  self.table_name = 'shopify_notice_deliveries'
  belongs_to :hook, class_name: 'Integrations::Hook'
  belongs_to :message, optional: true
  encrypts :data
  validates :generation, :event_key, :business_key, :customer_key, :event, :occurred_at, presence: true

  def test?
    event_key.start_with?('test:')
  end
end
