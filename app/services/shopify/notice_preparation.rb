class Shopify::NoticePreparation
  def initialize(delivery)
    @delivery = delivery
    @hook = delivery.hook
  end

  def perform
    setting = Shopify::NoticeSetting.find_by(hook: @hook)
    consent = Shopify::NoticeConsent.find_by(hook: @hook, customer_key: @delivery.customer_key)
    reason = Shopify::NoticeEligibility.new(@delivery, setting, consent).reason
    return @delivery.update!(status: 'skipped', reason: reason, data: nil) if reason

    inbox = setting.inbox
    contact_inbox = consent.contact.contact_inboxes.find_by(inbox: inbox)
    unless contact_inbox && contact_inbox.source_id == consent.contact.phone_number.delete_prefix('+')
      return @delivery.update!(status: 'skipped', reason: 'missing_whatsapp_identity', data: nil)
    end

    template = setting.template(@delivery.event)
    template_params = setting.events.fetch(@delivery.event).slice('name', 'language').merge('processed_params' => parameters(setting))
    template_params['namespace'] = template['namespace'] if template['namespace'].present?
    if template_params.fetch('processed_params').fetch('body').values.any?(&:blank?)
      return @delivery.update!(status: 'skipped', reason: 'missing_template_data', data: nil)
    end

    conversation = contact_inbox.conversations.order(created_at: :desc).first ||
                   Conversation.create!(account: @hook.account, inbox: inbox, contact: consent.contact, contact_inbox: contact_inbox)
    # Existing Message callbacks enqueue SendReplyJob; the core dispatches our metadata through NoticeSending.
    message = conversation.messages.create!(account: @hook.account, inbox: inbox, message_type: :outgoing,
                                            content: render_body(template, template_params),
                                            additional_attributes: { shopify_notice_id: @delivery.id, template_params: template_params,
                                                                     shopify_installation: @delivery.generation,
                                                                     shopify_template_digest: Digest::SHA256.hexdigest(template.to_json) })
    @delivery.update!(message: message, status: 'prepared', data: nil)
  end

  private

  def parameters(setting)
    data = JSON.parse(@delivery.data)
    mapping = setting.events.fetch(@delivery.event).fetch('body', {})
    { 'body' => mapping.transform_values { |field| data.fetch(field, '').to_s } }
  end

  def render_body(template, params)
    body = template.fetch('components').find { |item| item['type'] == 'BODY' }.fetch('text')
    params.fetch('processed_params').fetch('body').each { |key, value| body = body.gsub("{{#{key}}}", value) }
    body
  end
end
