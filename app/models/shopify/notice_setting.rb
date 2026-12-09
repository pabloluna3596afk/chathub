class Shopify::NoticeSetting < ApplicationRecord
  self.table_name = 'shopify_notice_settings'
  EVENTS = %w[order_created fulfillment_updated].freeze
  belongs_to :hook, class_name: 'Integrations::Hook'
  belongs_to :inbox, optional: true
  validates :hook_id, uniqueness: true

  def template(event)
    selection = events[event]
    return unless selection && valid_inbox?

    Array(inbox.channel.message_templates).find do |item|
      item['name'] == selection['name'] && item['language'] == selection['language'] && item['status'].casecmp?('approved')
    end
  end

  def valid_inbox?
    inbox&.channel_type == 'Channel::Whatsapp' && inbox.account_id == hook.account_id
  end
end
