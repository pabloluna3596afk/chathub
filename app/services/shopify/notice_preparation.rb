class Shopify::NoticePreparation
  def initialize(delivery)
    @delivery = delivery
    @hook = delivery.hook
  end

  def perform
    @setting = Shopify::NoticeSetting.find_by(hook: @hook)
    @consent = Shopify::NoticeConsent.find_by(hook: @hook, generation: @delivery.generation, customer_key: @delivery.customer_key)
    reason = Shopify::NoticeEligibility.new(@delivery, @setting, @consent).reason
    return skip(reason) if reason

    @contact_inbox = @consent.contact.contact_inboxes.find_by(inbox: @setting.inbox)
    return skip('missing_whatsapp_identity') unless current_identity?

    @template_params = template_params
    return skip('missing_template_data') if @template_params.fetch('processed_params').fetch('body').values.any?(&:blank?)

    message = conversation.messages.create!(message_attributes)
    @delivery.update!(message: message, status: 'prepared', data: nil)
  end

  private

  def skip(reason)
    @delivery.update!(status: 'skipped', reason: reason, data: nil)
  end

  def current_identity?
    @contact_inbox && @contact_inbox.source_id == @consent.contact.phone_number.delete_prefix('+')
  end

  def template_params
    @template = @setting.template(@delivery.event)
    selection = @setting.events.fetch(@delivery.event).slice('name', 'language')
    selection['namespace'] = @template['namespace'] if @template['namespace'].present?
    selection.merge('processed_params' => parameters)
  end

  def parameters
    data = JSON.parse(@delivery.data)
    mapping = @setting.events.fetch(@delivery.event).fetch('body')
    { 'body' => mapping.transform_values { |field| data.fetch(field, '').to_s } }
  end

  def conversation
    @contact_inbox.conversations.order(created_at: :desc).first ||
      Conversation.create!(account: @hook.account, inbox: @setting.inbox, contact: @consent.contact, contact_inbox: @contact_inbox)
  end

  def message_attributes
    { account: @hook.account, inbox: @setting.inbox, message_type: :outgoing, content: rendered_body,
      additional_attributes: { shopify_notice_id: @delivery.id, template_params: @template_params,
                               shopify_installation: @delivery.generation, shopify_test: @delivery.test?,
                               shopify_template_digest: Digest::SHA256.hexdigest(@template.to_json) } }
  end

  def rendered_body
    body = @template.fetch('components').find { |item| item['type'] == 'BODY' }.fetch('text')
    @template_params.fetch('processed_params').fetch('body').each { |key, value| body = body.gsub("{{#{key}}}", value) }
    body
  end
end
