class Whatsapp::CampaignConversationAttributor
  pattr_initialize [:conversation!, :inbox!, :message_payload!, :outgoing_echo]

  def perform
    return unless attributable?

    context_id = message_payload.dig(:context, :id)
    return record_possible_reply if context_id.blank?

    recipient = recipient_scope.find_by(source_id: context_id)
    return unless recipient

    # Keep the conversation's origin; later campaign replies carry their own context in the history.
    conversation.update!(campaign_id: recipient.campaign_id) if conversation.campaign_id.blank?
    record_campaign_message(recipient)
  end

  private

  def record_possible_reply
    return unless message_payload[:type] == 'text'

    reply = conversation.messages.find_by(source_id: message_payload[:id])
    return unless reply&.incoming? && reply.content.present?

    recipient = possible_recipient(reply)
    return unless recipient

    # Presentation only: no campaign attribution, template message or reply-to link.
    reply.update!(additional_attributes: reply.additional_attributes.merge('possible_campaign_recipient_id' => recipient.id))
  end

  def recipient_scope
    CampaignRecipient.where(account_id: inbox.account_id, inbox_id: inbox.id, contact_id: conversation.contact_id)
  end

  def possible_recipient(reply)
    recipients = recipient_scope.where(status: [:sent, :delivered, :read])
                                .where(sent_at: (reply.created_at - 24.hours)..reply.created_at).limit(2).to_a
    return unless recipients.one?

    recipient = recipients.first
    recipient if first_possible_reply_id(recipient, reply) == reply.id
  end

  def first_possible_reply_id(recipient, reply)
    Message.incoming.joins(:conversation)
           .where(conversations: { account_id: inbox.account_id, inbox_id: inbox.id, contact_id: conversation.contact_id })
           .where(created_at: recipient.sent_at..reply.created_at).order(:created_at, :id).pick(:id)
  end

  def attributable?
    !outgoing_echo && inbox.account.feature_enabled?(:whatsapp_campaign)
  end

  # A campaign opens no conversation when it is sent, so the template has no message in the chat. When the customer answers,
  # the conversation exists: show what they were sent, dated when it was sent so it reads before their reply. The message
  # carries the WhatsApp id it was sent with, so it is never sent again, and it must never block the customer's message.
  def record_campaign_message(recipient)
    campaign = recipient.campaign
    return if campaign.template_params.blank?

    campaign_message = conversation.messages.find_by(source_id: recipient.source_id)
    return link_reply_to(campaign_message) if campaign_message

    template_params = rendered_template_params(campaign)
    return if template_params.blank?

    last_activity_at = conversation.last_activity_at
    campaign_message = create_campaign_message(campaign, recipient, template_params)
    link_reply_to(campaign_message)
    # The message is older than the reply: it must not pull the conversation back in the list.
    conversation.update_columns(last_activity_at: last_activity_at) # rubocop:disable Rails/SkipsModelValidations
  rescue StandardError => e
    Rails.logger.error "Whatsapp campaign message not recorded for conversation #{conversation.id}: #{e.message}"
  end

  # The reply was saved before this message existed, so it only knows the WhatsApp id it answered: point it at the message.
  def link_reply_to(campaign_message)
    reply = conversation.messages.find_by(source_id: message_payload[:id])
    return if reply.blank? || reply.content_attributes['in_reply_to'].present?

    reply.update!(content_attributes: reply.content_attributes.merge('in_reply_to' => campaign_message.id))
  end

  def rendered_template_params(campaign)
    Whatsapp::LiquidTemplateProcessorService.new(campaign: campaign, contact: conversation.contact)
                                            .process_template_params(campaign.template_params)
  end

  def create_campaign_message(campaign, recipient, template_params)
    conversation.messages.create!(
      account_id: conversation.account_id,
      inbox_id: conversation.inbox_id,
      message_type: :outgoing,
      status: :delivered,
      sender: campaign.sender,
      content: recipient.message_content.presence || campaign.message.presence || campaign.title,
      source_id: recipient.source_id,
      created_at: recipient.sent_at || Time.current,
      additional_attributes: { campaign_id: campaign.id, template_params: template_params },
      content_attributes: { external_echo: true }
    )
  end
end
