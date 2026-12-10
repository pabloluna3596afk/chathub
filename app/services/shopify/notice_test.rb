class Shopify::NoticeTest
  SCHEMA = {
    'type' => 'object', 'additionalProperties' => false, 'required' => %w[customer_id event values confirmed request_id],
    'properties' => {
      'customer_id' => { 'type' => 'string', 'pattern' => '^gid://shopify/Customer/[1-9][0-9]*$', 'not' => { 'pattern' => '[\r\n]' } },
      'event' => { 'enum' => Shopify::NoticeSetting::EVENTS }, 'confirmed' => { 'type' => 'boolean' },
      'preview_digest' => { 'type' => 'string', 'pattern' => '^[0-9a-f]{64}$', 'not' => { 'pattern' => '[\r\n]' } },
      'request_id' => { 'type' => 'string', 'pattern' => '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
                        'not' => { 'pattern' => '[\r\n]' } },
      'values' => { 'type' => 'object', 'propertyNames' => { 'enum' => Shopify::NoticeConfiguration::BODY_FIELDS },
                    'additionalProperties' => { 'type' => 'string', 'maxLength' => 500 } }
    },
    'if' => { 'properties' => { 'confirmed' => { 'const' => true } } },
    'then' => { 'required' => ['preview_digest'] }
  }.freeze

  def initialize(hook:, input:)
    @hook = hook
    @input = input
  end

  def perform
    raise ActionController::BadRequest unless JSONSchemer.schema(SCHEMA).valid?(@input)

    @hook.with_lock do
      @setting = Shopify::NoticeSetting.find_by(hook: @hook)
      @delivery = build_delivery
      @consent = Shopify::NoticeConsent.find_by(hook: @hook, generation: @delivery.generation, customer_key: @delivery.customer_key)
      reason = Shopify::NoticeEligibility.new(@delivery, @setting, @consent).reason
      raise ActionController::BadRequest, reason if reason

      body = rendered_body
      return preview(body) unless @input.fetch('confirmed')

      raise ActionController::BadRequest, 'configuration_changed' unless @input.fetch('preview_digest') == preview_digest(body)

      enqueue
    end
  end

  private

  def preview(body)
    { contact: @consent.contact.slice('id', 'name', 'phone_number'), content: body, preview_digest: preview_digest(body) }
  end

  def preview_digest(body)
    Digest::SHA256.hexdigest([@delivery.generation, @consent.contact_id, @consent.contact.phone_number,
                              @setting.inbox_id, @setting.template(@delivery.event), body].to_json)
  end

  def build_delivery
    key = "test:#{@input.fetch('request_id')}"
    Shopify::NoticeDelivery.new(hook: @hook, generation: @hook.settings.fetch('installation_generation'), event_key: key,
                                business_key: key, customer_key: Shopify::NoticeConsent.customer_key(@hook, @input.fetch('customer_id')),
                                event: @input.fetch('event'), occurred_at: Time.current, data: @input.fetch('values').to_json)
  end

  def rendered_body
    template = @setting.template(@delivery.event)
    body = template.fetch('components').find { |item| item['type'] == 'BODY' }.fetch('text')
    @setting.events.fetch(@delivery.event).fetch('body').each do |key, field|
      value = @input.fetch('values')[field]
      raise ActionController::BadRequest, 'missing_template_data' if value.blank?

      body = body.gsub("{{#{key}}}", value)
    end
    body
  end

  def enqueue
    existing = Shopify::NoticeDelivery.find_by(hook: @hook, generation: @delivery.generation, event_key: @delivery.event_key)
    return { delivery_id: existing.id } if existing

    @delivery.save!
    Shopify::PrepareNoticeJob.perform_later(@delivery.id)
    Shopify::NoticeRetentionJob.set(wait: 24.hours).perform_later(@delivery.id)
    Shopify::NoticeRetentionJob.set(wait: 30.days).perform_later(@delivery.id)
    { delivery_id: @delivery.id }
  end
end
