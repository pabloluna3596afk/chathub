class Shopify::NoticeSending
  def initialize(message)
    @message = message
  end

  def perform
    delivery = Shopify::NoticeDelivery.find_by(id: @message.additional_attributes.fetch('shopify_notice_id'), message_id: @message.id)
    return unless delivery

    delivery.hook.with_lock do
      delivery.reload
      @message.reload
      # A process crash after claiming the provider call must never cause a second call.
      return unless delivery.status == 'prepared'

      setting = Shopify::NoticeSetting.find_by(hook: delivery.hook)
      consent = Shopify::NoticeConsent.find_by(hook: delivery.hook, customer_key: delivery.customer_key)
      reason = Shopify::NoticeEligibility.new(delivery, setting, consent).reason
      reason ||= 'missing_whatsapp_identity' unless current_identity?(consent)
      reason ||= 'configuration_changed' unless current_template?(setting, delivery)
      if reason
        delivery.update!(status: 'skipped', reason: reason)
        @message.update!(status: :failed, external_error: "Shopify: #{reason}")
        return
      end

      # This durable claim commits before external I/O. Unknown outcomes are retained for manual reconciliation.
      delivery.update!(status: 'uncertain', reason: 'provider_outcome_unknown')
    end
    return unless delivery.status == 'uncertain'

    # Reacquire installation lock: disconnect/redaction and provider delivery serialize on the same hook.
    delivery.hook.with_lock do
      consent = Shopify::NoticeConsent.find_by(hook: delivery.hook, customer_key: delivery.customer_key)
      reason = Shopify::NoticeEligibility.new(delivery, Shopify::NoticeSetting.find_by(hook: delivery.hook), consent).reason
      reason ||= 'missing_whatsapp_identity' unless current_identity?(consent)
      reason ||= 'configuration_changed' unless current_template?(Shopify::NoticeSetting.find_by(hook: delivery.hook), delivery)
      return delivery.update!(status: 'skipped', reason: reason) if reason

      Whatsapp::SendOnWhatsappService.new(message: @message).perform
      @message.reload
      if @message.source_id.present?
        delivery.update!(status: 'sent', reason: nil)
      elsif @message.failed?
        delivery.update!(status: 'failed', reason: 'provider_rejected')
      end
    end
  end

  private

  def current_identity?(consent)
    return false unless consent&.contact&.phone_number.present?

    contact_inbox = @message.conversation.contact_inbox.reload
    consent&.contact_id == contact_inbox.contact_id && contact_inbox.source_id == consent.contact.phone_number.delete_prefix('+')
  end

  def current_template?(setting, delivery)
    template = setting&.template(delivery.event)
    return false unless template

    Digest::SHA256.hexdigest(template.to_json) == @message.additional_attributes.fetch('shopify_template_digest') &&
      setting.inbox_id == @message.inbox_id
  end
end
