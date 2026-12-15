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
        if stale_receipt?(hook)
          finish!('stale')
          return
        end
        outcome = dispatch(hook)
        finish!(outcome) unless @uninstallation_error
      end
    end
    raise @uninstallation_error if @uninstallation_error
  end

  private

  attr_reader :receipt

  def stale_receipt?(hook)
    unattributed_privacy = COMPLIANCE_TOPICS.include?(receipt.topic) && hook && receipt.installation_generation.nil?
    unattributed_privacy || (COMPLIANCE_TOPICS.exclude?(receipt.topic) && stale?(hook))
  end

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
      uninstall(hook)
    when 'app/scopes_update'
      update_scopes(hook) if hook&.enabled?
    when *NOTICE_TOPICS
      return notify(hook)
    when *COMPLIANCE_TOPICS
      privacy(hook)
    end
    'processed'
  end

  def uninstall(hook, delete_hook: false)
    Shopify::UninstallationService.new(hook: hook, occurred_at: receipt.occurred_at, delete_hook: delete_hook).perform if hook
  rescue StandardError => e
    @uninstallation_error = e
  end

  def notify(hook)
    omission = notice_omission(hook)
    return omission if omission

    payload = receipt.payload
    if receipt.topic.start_with?('fulfillments/')
      lookup = Shopify::FulfillmentOrderLookup.new(hook: hook, payload: payload)
      payload = lookup.perform
      return "omitted_#{lookup.omission}" unless payload
    end

    Shopify::NoticeDispatcher.new(hook: hook, topic: receipt.topic, payload: payload,
                                  event_id: receipt.event_id, occurred_at: receipt.occurred_at).perform
    'processed'
  end

  def notice_omission(hook)
    return 'omitted_inactive_installation' unless hook&.enabled? && Shopify::FeatureGate.enabled?(account: hook.account)
    return 'omitted_expired' if receipt.occurred_at < 24.hours.ago
    return 'omitted_disabled' unless Shopify::NoticeSetting.find_by(hook: hook)&.enabled?

    nil
  end

  def update_scopes(hook)
    scopes = receipt.payload.fetch('current')
    hook.with_lock do
      last_update = hook.settings['scopes_updated_at']
      return if last_update && Time.iso8601(last_update) > receipt.occurred_at

      # Signed scope revocations must persist even when the account feature is disabled.
      hook.update_columns(settings: hook.settings.merge('scope' => scopes.join(','), 'scopes_updated_at' => receipt.occurred_at.iso8601(6))) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def privacy(hook)
    invalidate_pending! if receipt.topic == 'shop/redact' && hook.nil?
    return unless hook

    service = Shopify::CustomerPrivacy.new(hook: hook, payload: receipt.payload, generation: receipt.installation_generation)
    case receipt.topic
    when 'customers/data_request'
      service.export
    when 'customers/redact'
      service.redact
      purge_payloads!(hook, customer_id: receipt.payload.dig('customer', 'id'))
    when 'shop/redact'
      redact_shop(hook, service)
    end
  end

  def redact_shop(hook, service)
    current_generation = !stale?(hook)
    invalidate_pending! if current_generation
    service.redact_shop
    purge_payloads!(hook)
    uninstall(hook, delete_hook: true) if current_generation
  end

  def purge_payloads!(hook, customer_id: nil)
    ShopifyWebhookReceipt.where(hook_id: hook.id,
                                installation_generation: receipt.installation_generation).where.not(id: receipt.id).find_each do |previous|
      next if customer_id && previous.payload&.dig('customer', 'id') != customer_id

      previous.update!(payload: nil, processed_at: previous.processed_at || Time.current, outcome: 'redacted')
    end
  end

  def invalidate_pending!
    ShopifyInstallationIntent.invalidate_shop!(receipt.shop, before: receipt.occurred_at)
    Shopify::PendingInstallation.invalidate_shop!(shop: receipt.shop)
  end

  def finish!(outcome)
    receipt.update!(processed_at: Time.current, outcome: outcome, payload: nil)
  end
end
