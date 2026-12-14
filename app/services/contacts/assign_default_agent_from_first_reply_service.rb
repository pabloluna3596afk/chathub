class Contacts::AssignDefaultAgentFromFirstReplyService
  pattr_initialize [:message!]

  def perform
    return unless human_reply?
    return unless message.account.contact_owner_auto_set?
    return unless message.account.users.exists?(id: message.sender_id)

    contact = message.conversation.contact
    contact.with_lock do
      contact.update!(assigned_agent: message.sender) if contact.assigned_agent_id.nil?
    end
  end

  private

  def human_reply?
    message.outgoing? && !message.private? && message.additional_attributes['campaign_id'].blank? && message.sender.is_a?(User)
  end
end
