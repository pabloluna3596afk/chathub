class Shopify::CustomerPrivacy
  def initialize(hook:, payload:, generation:)
    @hook = hook
    @payload = payload
    @generation = generation
    raise ArgumentError, 'installation generation required' if generation.blank?
  end

  def export
    @hook.with_lock do
      key = customer_key
      consent = consents.find_by(customer_key: key)
      deliveries = notices.where(customer_key: key)
      messages = Message.where(id: deliveries.select(:message_id))
      data = {
        consent: consent&.slice('granted', 'evidence', 'created_at', 'updated_at'),
        notices: deliveries.map { |row| row.slice('event', 'status', 'reason', 'occurred_at', 'data') },
        messages: messages.map { |message| message.slice('id', 'content', 'status', 'source_id', 'created_at') }
      }
      record = exports.create!(customer_key: key, data: data.to_json, expires_at: 24.hours.from_now)
      Shopify::NoticeRetentionJob.set(wait: 24.hours).perform_later(nil, export_id: record.id)
      { export_id: record.id, expires_at: record.expires_at }
    end
  end

  def redact
    @hook.with_lock do
      key = customer_key
      purge(notices.where(customer_key: key))
      exports.where(customer_key: key).delete_all
      consent = consents.find_or_initialize_by(customer_key: key)
      consent.update!(granted: false, redacted: true, contact: nil, evidence: nil)
    end
  end

  def redact_shop
    @hook.with_lock do
      Shopify::Catalog.where(hook: @hook, generation: @generation).destroy_all
      if @hook.settings.fetch('installation_generation') == @generation
        Shopify::NoticeSetting.find_by(hook: @hook)&.update!(enabled: false)
        @hook.update!(status: :disabled)
      end
      purge(notices)
      exports.delete_all
      consents.find_each do |consent|
        consent.update!(granted: false, redacted: true, contact: nil, evidence: nil)
      end
    end
  end

  private

  def notices
    Shopify::NoticeDelivery.where(hook: @hook, generation: @generation)
  end

  def consents
    Shopify::NoticeConsent.where(hook: @hook, generation: @generation)
  end

  def exports
    Shopify::PrivacyExport.where(hook: @hook, generation: @generation)
  end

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
