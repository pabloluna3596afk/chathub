class Webhooks::ShopifyController < ActionController::API
  COMPLIANCE_TOPICS = Shopify::WebhookProcessing::COMPLIANCE_TOPICS
  MANDATORY_CLEANUP_TOPICS = (COMPLIANCE_TOPICS + %w[app/uninstalled app/scopes_update]).freeze

  before_action :verify_hmac!

  def events
    topic = request.headers['X-Shopify-Topic']
    return head :not_found unless Shopify::WebhookProcessing::TOPICS.include?(topic)
    return head :not_found unless MANDATORY_CLEANUP_TOPICS.include?(topic) || Shopify::FeatureGate.enabled?

    receipt = persist_receipt!(topic)
    if topic == 'app/uninstalled'
      Shopify::WebhookProcessing.new(receipt: receipt).perform
    elsif receipt.processed_at.nil?
      Shopify::WebhookProcessingJob.perform_later(receipt.id)
    end
    Shopify::RetentionJob.set(wait: 24.hours).perform_later
    Shopify::RetentionJob.set(wait: 30.days).perform_later
    head :ok
  rescue JSON::ParserError, ArgumentError, KeyError, Shopify::Installation::Invalid
    head :unprocessable_entity
  end

  private

  def verify_hmac!
    secret = GlobalConfigService.load('SHOPIFY_CLIENT_SECRET', nil)
    return head :unauthorized if secret.blank?

    raw_body = request.raw_post
    signature = request.headers['X-Shopify-Hmac-SHA256']
    computed = Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', secret, raw_body))
    head :unauthorized unless signature.present? && ActiveSupport::SecurityUtils.secure_compare(computed, signature)
  end

  def persist_receipt!(topic)
    shop, event_id, occurred_at = webhook_identity!
    payload = JSON.parse(request.raw_post)
    validate_payload!(payload, topic)

    Shopify::Installation.with_shop_lock(shop) do
      hook = Integrations::Hook.find_by(app_id: 'shopify', reference_id: shop)
      ShopifyWebhookReceipt.create_or_find_by!(shop: shop, event_id: event_id, topic: topic) do |receipt|
        receipt.hook = hook
        receipt.installation_generation = Shopify::Installation.generation_at(hook, occurred_at) if hook
        receipt.occurred_at = occurred_at
        receipt.payload = Shopify::WebhookProcessing.minimal_payload(payload)
      end
    end
  end

  def webhook_identity!
    shop = request.headers['X-Shopify-Shop-Domain']
    event_id = request.headers['X-Shopify-Event-Id'].presence || request.headers['X-Shopify-Webhook-Id']
    raise Shopify::Installation::Invalid unless shop.is_a?(String) && Shopify::ShopDomain.valid?(shop) && shop == Shopify::ShopDomain.normalize(shop)
    raise Shopify::Installation::Invalid unless event_id.is_a?(String) && event_id.match?(/\A[0-9a-f-]{36}\z/i)

    [shop, event_id, Time.iso8601(request.headers.fetch('X-Shopify-Triggered-At'))]
  end

  def validate_payload!(payload, topic)
    raise Shopify::Installation::Invalid unless payload.is_a?(Hash)

    if %w[customers/data_request customers/redact].include?(topic)
      validate_customer_id!(payload)
    elsif topic == 'app/scopes_update'
      scopes = payload['current']
      raise Shopify::Installation::Invalid unless scopes.is_a?(Array) && scopes.all?(String)
    end
  end

  def validate_customer_id!(payload)
    customer = payload.fetch('customer')
    raise Shopify::Installation::Invalid unless customer.is_a?(Hash)

    customer_id = customer.fetch('id')
    raise Shopify::Installation::Invalid unless customer_id.is_a?(Integer) && customer_id.positive?
  end
end
