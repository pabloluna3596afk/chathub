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
      selection = @message.additional_attributes.fetch('template_params').slice('name', 'language')
      reason ||= 'configuration_changed' unless setting&.events&.dig(delivery.event)&.slice('name', 'language') == selection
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
end
