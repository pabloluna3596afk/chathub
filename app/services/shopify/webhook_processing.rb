class Shopify::WebhookProcessing
  COMPLIANCE_TOPICS = %w[customers/data_request customers/redact shop/redact].freeze
  NOTICE_TOPICS = %w[orders/create orders/paid fulfillments/create fulfillments/update].freeze
  TOPICS = (COMPLIANCE_TOPICS + NOTICE_TOPICS + %w[app/uninstalled app/scopes_update]).freeze
  PAYLOAD_FIELDS = %w[id admin_graphql_api_id shop_id shop_domain myshopify_domain name order_number order_id created_at updated_at
                      financial_status fulfillment_status total_price currency phone email tracking_company tracking_number tracking_numbers
                      tracking_url tracking_urls shipment_status status orders_requested orders_to_redact current].freeze

  def self.minimal_payload(payload)
    result = payload.slice(*PAYLOAD_FIELDS)
    result['customer'] = payload['customer'].slice('id', 'phone', 'email') if payload['customer'].is_a?(Hash)
    result['data_request'] = payload['data_request'].slice('id') if payload['data_request'].is_a?(Hash)
    result
  end

  def initialize(receipt:)
    @receipt = receipt
  end

  def perform
    Shopify::Installation.with_shop_lock(receipt.shop) do
      receipt.with_lock do
        return if receipt.processed_at

        hook = receipt.hook
        if stale?(hook)
          finish!('stale')
          return
        end
        dispatch(hook)
        finish!('processed')
      end
    end
  end

  private

  attr_reader :receipt

  def stale?(hook)
    return false unless hook
    return true if receipt.installation_generation != hook.settings['installation_generation']

    connected_at = hook.settings['connected_at']
    connected_at.present? && receipt.occurred_at < Time.iso8601(connected_at)
  end

  def dispatch(hook)
    case receipt.topic
    when 'app/uninstalled'
      invalidate_pending!
      Shopify::UninstallationService.new(hook: hook, occurred_at: receipt.occurred_at).perform if hook
    when 'app/scopes_update'
      update_scopes(hook) if hook&.enabled?
    when *NOTICE_TOPICS
      return unless hook&.enabled? && Shopify::FeatureGate.enabled?(account: hook.account)

      Shopify::NoticeDispatcher.new(hook: hook, topic: receipt.topic, payload: receipt.payload,
                                    event_id: receipt.event_id, occurred_at: receipt.occurred_at).perform
    when *COMPLIANCE_TOPICS
      privacy(hook)
    end
  end

  def update_scopes(hook)
    scopes = receipt.payload.fetch('current')
    raise Shopify::Installation::Invalid, 'Invalid Shopify scopes update' unless scopes.is_a?(Array) && scopes.all? { |scope| scope.is_a?(String) }

    hook.with_lock do
      last_update = hook.settings['scopes_updated_at']
      return if last_update && Time.iso8601(last_update) > receipt.occurred_at

      hook.update!(settings: hook.settings.merge('scope' => scopes.join(','), 'scopes_updated_at' => receipt.occurred_at.iso8601(6)))
    end
  end

  def privacy(hook)
    invalidate_pending! if receipt.topic == 'shop/redact'
    return unless hook

    service = Shopify::CustomerPrivacy.new(hook: hook, payload: receipt.payload)
    case receipt.topic
    when 'customers/data_request'
      service.export
    when 'customers/redact'
      service.redact
      purge_payloads!(hook, customer_id: receipt.payload.dig('customer', 'id'))
    when 'shop/redact'
      service.redact_shop
      purge_payloads!(hook)
      Shopify::UninstallationService.new(hook: hook, occurred_at: receipt.occurred_at, delete_hook: true).perform
    end
  end

  def purge_payloads!(hook, customer_id: nil)
    ShopifyWebhookReceipt.where(hook_id: hook.id).where.not(id: receipt.id).find_each do |previous|
      next if customer_id && previous.payload&.dig('customer', 'id') != customer_id

      previous.update!(payload: nil, processed_at: previous.processed_at || Time.current, outcome: 'redacted')
    end
  end

  def invalidate_pending!
    ShopifyInstallationIntent.where(shop: receipt.shop, consumed_at: nil).where(created_at: ..receipt.occurred_at)
                             .update_all(credentials: nil, consumed_at: Time.current)
    Shopify::PendingInstallation.invalidate_shop!(shop: receipt.shop)
  end

  def finish!(outcome)
    receipt.update!(processed_at: Time.current, outcome: outcome, payload: nil)
  end
end
