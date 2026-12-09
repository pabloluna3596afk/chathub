class ShopifyWebhookReceipt < ApplicationRecord
  belongs_to :hook, class_name: 'Integrations::Hook', optional: true
  serialize :payload, coder: JSON
  encrypts :payload
end
