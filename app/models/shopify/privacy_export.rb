class Shopify::PrivacyExport < ApplicationRecord
  self.table_name = 'shopify_privacy_exports'
  belongs_to :hook, class_name: 'Integrations::Hook'
  encrypts :data
  validates :customer_key, :generation, :expires_at, :data, presence: true
end
