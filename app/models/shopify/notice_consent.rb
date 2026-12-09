class Shopify::NoticeConsent < ApplicationRecord
  self.table_name = 'shopify_notice_consents'
  PURPOSE = 'order_notifications'.freeze
  belongs_to :hook, class_name: 'Integrations::Hook'
  belongs_to :contact, optional: true
  encrypts :evidence
  validates :customer_key, :generation, presence: true
  validates :customer_key, uniqueness: { scope: [:hook_id, :generation] }

  def self.customer_key(hook, customer_id)
    OpenSSL::HMAC.hexdigest('SHA256', Rails.application.key_generator.generate_key('shopify-customer-privacy'), "#{hook.id}:#{customer_id}")
  end
end
