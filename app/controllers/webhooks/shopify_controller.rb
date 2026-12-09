class Webhooks::ShopifyController < ActionController::API
  COMPLIANCE_TOPICS = Shopify::WebhookProcessing::COMPLIANCE_TOPICS
  MANDATORY_CLEANUP_TOPICS = (COMPLIANCE_TOPICS + %w[app/uninstalled]).freeze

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
    shop = request.headers['X-Shopify-Shop-Domain']
    event_id = request.headers['X-Shopify-Event-Id'].presence || request.headers['X-Shopify-Webhook-Id']
    raise Shopify::Installation::Invalid unless shop.is_a?(String) && Shopify::ShopDomain.valid?(shop) && shop == Shopify::ShopDomain.normalize(shop)
    raise Shopify::Installation::Invalid unless event_id.is_a?(String) && event_id.match?(/\A[0-9a-f-]{36}\z/i)

    occurred_at = Time.iso8601(request.headers.fetch('X-Shopify-Triggered-At'))
    payload = JSON.parse(request.raw_post)
    raise Shopify::Installation::Invalid unless payload.is_a?(Hash)

    Shopify::Installation.with_shop_lock(shop) do
      hook = Integrations::Hook.find_by(app_id: 'shopify', reference_id: shop)
      ShopifyWebhookReceipt.create_or_find_by!(shop: shop, event_id: event_id, topic: topic) do |receipt|
        receipt.hook = hook
        receipt.installation_generation = hook&.settings&.fetch('installation_generation', nil)
        receipt.occurred_at = occurred_at
        receipt.payload = Shopify::WebhookProcessing.minimal_payload(payload)
      end
    end
  end
end
