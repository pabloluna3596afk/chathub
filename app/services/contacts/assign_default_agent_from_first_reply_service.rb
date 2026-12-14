class Contacts::AssignDefaultAgentFromFirstReplyService
  pattr_initialize [:message!]

  def perform
    return unless message.sender.is_a?(User)
    return unless message.account.contact_owner_auto_set?
    return unless message.account.users.exists?(id: message.sender_id)

    contact = message.conversation.contact
    contact.with_lock do
      return if contact.assigned_agent_id.present?

      contact.update!(assigned_agent: message.sender) if first_human_reply?
    end
  end

  private

  def first_human_reply?
    message.conversation.messages.contact_owner_human_replies.reorder(:id).first == message
  end
end
