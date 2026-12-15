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
        linked_contact_ids: linked_contacts(customer_id: customer_gid).pluck(:id),
        consent: consent&.slice('granted', 'evidence', 'created_at', 'updated_at'),
        notices: deliveries.map { |row| row.slice('event', 'status', 'reason', 'occurred_at', 'data') },
        messages: messages.map { |message| message.slice('id', 'content', 'status', 'source_id', 'created_at') }
      }
      persist_export(customer_key: key, data: data)
    end
  end

  def redact
    @hook.with_lock do
      key = customer_key
      clear_customer_selections(customer_id: customer_gid)
      purge(notices.where(customer_key: key))
      exports.where(customer_key: key).delete_all
      consent = consents.find_or_initialize_by(customer_key: key)
      consent.update!(granted: false, redacted: true, contact: nil, evidence: nil)
    end
  end

  def redact_shop
    @hook.with_lock do
      clear_customer_selections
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

  def persist_export(customer_key:, data:)
    record = exports.create!(customer_key: customer_key, data: data.to_json, expires_at: 24.hours.from_now)
    Shopify::NoticeRetentionJob.set(wait: 24.hours).perform_later(nil, export_id: record.id)
    { export_id: record.id, expires_at: record.expires_at }
  end

  def linked_contacts(customer_id: nil)
    selection = { shop: @hook.reference_id, generation: @generation }
    selection[:id] = customer_id if customer_id
    @hook.account.contacts.where('additional_attributes @> ?', { shopify_customer: selection }.to_json)
  end

  def clear_customer_selections(customer_id: nil)
    linked_contacts(customer_id: customer_id).find_each do |contact|
      Shopify::CustomerSelection.new(hook: @hook, contact: contact).clear(expected: contact.shopify_customer)
    end
  end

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
    Shopify::NoticeConsent.customer_key(@hook, customer_gid)
  end

  def customer_gid
    customer_id = @payload.fetch('customer').fetch('id')
    raise ArgumentError, 'customer id required' if customer_id.blank?

    "gid://shopify/Customer/#{customer_id}"
  end

  def purge(deliveries)
    # Delete only messages owned by these deliveries, keeping unrelated conversation history.
    Message.where(id: deliveries.select(:message_id)).find_each(&:destroy!)
    deliveries.delete_all
  end
end
