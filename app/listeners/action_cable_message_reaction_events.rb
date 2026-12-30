module ActionCableMessageReactionEvents
  def message_reaction_updated(event)
    message, account = extract_message_and_account(event)
    conversation = message.conversation
    tokens = inbox_user_tokens(conversation) & user_tokens(account, message_broadcast_members(conversation, message))
    data = message.push_event_data.merge(
      reaction_only: true,
      whatsapp_reaction: Conversations::WhatsappReactionPreview.load([conversation])[conversation.id]
    )
    broadcast_message_to_agents_and_contact(account, tokens, Events::Types::MESSAGE_UPDATED, message, data)
  end
end
