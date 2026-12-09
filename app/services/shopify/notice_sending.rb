class Shopify::NoticeSending
  def initialize(message)
    @message = message
  end

  def perform
    @delivery = Shopify::NoticeDelivery.find_by(id: @message.additional_attributes.fetch('shopify_notice_id'), message_id: @message.id)
    return unless @delivery
    return unless claim

    # The claim committed before external I/O; a crashed worker cannot blindly resend.
    @delivery.hook.with_lock do
      @delivery.reload
      @message.reload
      reason = omission
      return skip(reason) if reason

      Whatsapp::SendOnWhatsappService.new(message: @message).perform
      reconcile
    end
  rescue ActiveRecord::RecordNotFound
    # GDPR may have removed the owned message or delivery between the two locks.
    nil
  end

  private

  def claim
    @delivery.hook.with_lock do
      @delivery.reload
      @message.reload
      return false unless @delivery.status == 'prepared'

      reason = omission
      if reason
        skip(reason)
        return false
      end

      @delivery.update!(status: 'uncertain', reason: 'provider_outcome_unknown')
    end
  end

  def omission
    setting = Shopify::NoticeSetting.find_by(hook: @delivery.hook)
    consent = Shopify::NoticeConsent.find_by(hook: @delivery.hook, generation: @delivery.generation, customer_key: @delivery.customer_key)
    reason = Shopify::NoticeEligibility.new(@delivery, setting, consent).reason
    return reason if reason
    return 'missing_whatsapp_identity' unless current_identity?(consent)
    return 'configuration_changed' unless current_template?(setting)

    nil
  end

  def skip(reason)
    @delivery.update!(status: 'skipped', reason: reason)
    @message.update!(status: :failed, external_error: "Shopify: #{reason}")
  end

  def reconcile
    @message.reload
    if @message.source_id.present?
      @delivery.update!(status: 'sent', reason: nil)
    elsif @message.failed?
      @delivery.update!(status: 'failed', reason: 'provider_rejected')
    end
  end

  def current_identity?(consent)
    contact_inbox = @message.conversation.contact_inbox.reload
    consent.contact_id == contact_inbox.contact_id && contact_inbox.source_id == consent.contact.phone_number.delete_prefix('+')
  end

  def current_template?(setting)
    template = setting.template(@delivery.event)
    Digest::SHA256.hexdigest(template.to_json) == @message.additional_attributes.fetch('shopify_template_digest') &&
      setting.inbox_id == @message.inbox_id
  end
end
