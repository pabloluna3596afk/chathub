class Captain::Tools::Copilot::GetConversationService < Captain::Tools::BaseTool
  include Captain::Copilot::ConversationAccess

  def self.name
    'get_conversation'
  end
  description 'Get details of a conversation including messages and contact information'

  parameter :conversation_id, type: :integer, description: 'ID of the conversation to retrieve', required: true

  def execute(conversation_id:)
    conversation = accessible_conversation(account: @assistant.account, user: @user, display_id: conversation_id)
    return 'Conversation not found' if conversation.blank?

    transcript = conversation.to_llm_text(
      exclude_custom_attributes: true,
      include_private_messages: false,
      message_limit: Captain::Copilot::Limits::CONVERSATION_MESSAGES,
      token_limit: Captain::Copilot::Limits::CONVERSATION_CHARACTERS
    ).gsub(/\+\d+ earlier messages not included/, '[transcripción recortada]')
    "Contact Labels: #{conversation.contact.label_list.join(', ')}\n#{transcript}"
  end

  def active?
    user_has_permission('conversation_manage') ||
      user_has_permission('conversation_unassigned_manage') ||
      user_has_permission('conversation_participating_manage')
  end
end
