class Shopify::CustomerPrivacy
  def initialize(hook:, payload:)
    @hook = hook
    @payload = payload
  end

  def export
    @hook.with_lock do
      key = customer_key
      consent = Shopify::NoticeConsent.find_by(hook: @hook, customer_key: key)
      deliveries = Shopify::NoticeDelivery.where(hook: @hook, customer_key: key)
      messages = Message.where(id: deliveries.select(:message_id))
      data = {
        consent: consent&.slice('granted', 'evidence', 'created_at', 'updated_at'),
        notices: deliveries.map { |row| row.slice('event', 'status', 'reason', 'occurred_at', 'data') },
        messages: messages.map { |message| message.slice('id', 'content', 'status', 'source_id', 'created_at') }
      }
      record = Shopify::PrivacyExport.create!(hook: @hook, customer_key: key, data: data.to_json, expires_at: 24.hours.from_now)
      Shopify::NoticeRetentionJob.set(wait: 24.hours).perform_later(nil, export_id: record.id)
      { export_id: record.id, expires_at: record.expires_at }
    end
  end

  def redact
    @hook.with_lock do
      key = customer_key
      purge(Shopify::NoticeDelivery.where(hook: @hook, customer_key: key))
      Shopify::PrivacyExport.where(hook: @hook, customer_key: key).delete_all
      consent = Shopify::NoticeConsent.find_or_initialize_by(hook: @hook, customer_key: key)
      consent.update!(granted: false, redacted: true, contact: nil, evidence: nil, generation: @hook.settings.fetch('installation_generation'))
    end
  end

  def redact_shop
    @hook.with_lock do
      Shopify::NoticeSetting.find_by(hook: @hook)&.update!(enabled: false)
      @hook.update!(status: :disabled)
      purge(Shopify::NoticeDelivery.where(hook: @hook))
      Shopify::PrivacyExport.where(hook: @hook).delete_all
      Shopify::NoticeConsent.where(hook: @hook).find_each do |consent|
        consent.update!(granted: false, redacted: true, contact: nil, evidence: nil)
      end
    end
  end

  private

  def customer_key
    customer_id = @payload.fetch('customer').fetch('id')
    raise ArgumentError, 'customer id required' if customer_id.blank?

    Shopify::NoticeConsent.customer_key(@hook, "gid://shopify/Customer/#{customer_id}")
  end

  def purge(deliveries)
    # Delete only messages owned by these deliveries, keeping unrelated conversation history.
    Message.where(id: deliveries.select(:message_id)).find_each(&:destroy!)
    deliveries.delete_all
  end
end
