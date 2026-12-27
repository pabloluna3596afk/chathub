class Whatsapp::CampaignConversationAttributor
  pattr_initialize [:conversation!, :inbox!, :message_payload!, :outgoing_echo]

  def perform
    return if outgoing_echo || !inbox.account.feature_enabled?(:whatsapp_campaign)

    context_id = message_payload.dig(:context, :id)
    return if context_id.blank?

    recipient = CampaignRecipient.find_by(account_id: inbox.account_id, inbox_id: inbox.id,
                                          contact_id: conversation.contact_id, source_id: context_id)
    return unless recipient

    conversation.update!(campaign_id: recipient.campaign_id) if conversation.campaign_id.blank?
  end
end
