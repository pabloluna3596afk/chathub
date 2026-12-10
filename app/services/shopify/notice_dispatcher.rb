class Shopify::NoticeDispatcher
  TOPICS = { 'orders/create' => 'order_created', 'orders/paid' => 'order_paid',
             'fulfillments/create' => 'fulfillment_updated', 'fulfillments/update' => 'fulfillment_updated' }.freeze

  def initialize(hook:, topic:, payload:, event_id:, occurred_at:)
    @hook = hook
    @topic = topic
    @payload = payload
    @event_id = event_id
    @occurred_at = occurred_at
  end

  def perform
    event = TOPICS.fetch(@topic)
    raise ArgumentError, 'event_id and occurred_at required' if @event_id.blank? || !@occurred_at.is_a?(Time)

    @hook.with_lock do
      generation = @hook.settings.fetch('installation_generation')
      existing = Shopify::NoticeDelivery.find_by(hook: @hook, generation: generation, event_key: Digest::SHA256.hexdigest(@event_id))
      return existing if existing

      dispatch(event, generation)
    end
  end

  private

  def dispatch(event, generation)
    customer_key = Shopify::NoticeConsent.customer_key(@hook, customer_id)
    consent = Shopify::NoticeConsent.find_by(hook: @hook, generation: generation, customer_key: customer_key)
    # A redaction tombstone is checked before persisting any new customer data.
    return if consent&.redacted?

    delivery = Shopify::NoticeDelivery.create_or_find_by!(hook: @hook, generation: generation, business_key: business_key(event)) do |row|
      row.assign_attributes(event_key: Digest::SHA256.hexdigest(@event_id), customer_key: customer_key,
                            event: event, occurred_at: @occurred_at, data: notice_data.to_json)
    end
    return delivery unless delivery.previously_new_record?

    reason = omission(event, consent)
    delivery.update!(status: 'skipped', reason: reason, data: nil) if reason
    Shopify::PrepareNoticeJob.perform_later(delivery.id) unless reason
    Shopify::NoticeRetentionJob.set(wait: 24.hours).perform_later(delivery.id)
    Shopify::NoticeRetentionJob.set(wait: 30.days).perform_later(delivery.id)
    delivery
  end

  def customer_id
    @payload.dig('customer', 'admin_graphql_api_id') || (@payload.dig('customer', 'id') && "gid://shopify/Customer/#{@payload.dig('customer', 'id')}")
  end

  def business_key(event)
    identity = [event, @payload.fetch('id')]
    identity += [@payload['status'], @payload['shipment_status'], tracking_numbers] if event == 'fulfillment_updated'
    Digest::SHA256.hexdigest(identity.to_json)
  end

  def notice_data
    @payload.slice('name', 'order_number', 'tracking_url', 'tracking_company', 'status', 'shipment_status')
            .merge('tracking_number' => tracking_numbers.join(', '))
  end

  def tracking_numbers
    (Array(@payload['tracking_numbers']) + Array(@payload['tracking_number'])).uniq.sort
  end

  def omission(event, consent)
    return 'expired' if @occurred_at < 24.hours.ago
    return 'state_only' if event == 'order_paid'
    return 'inactive_installation' unless @hook.enabled?
    return 'missing_customer' if customer_id.blank?
    return 'no_consent' unless current_consent?(consent)

    fulfillment_omission(event)
  end

  def fulfillment_omission(event)
    return 'irrelevant_transition' if event == 'fulfillment_updated' && !relevant_fulfillment?

    nil
  end

  def relevant_fulfillment?
    @payload['status'] == 'success' && (@payload['tracking_number'].present? || Array(@payload['tracking_numbers']).any?)
  end

  def current_consent?(consent)
    consent&.granted? && consent.generation == @hook.settings.fetch('installation_generation')
  end
end
