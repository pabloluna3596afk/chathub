class Conversations::WhatsappReactionPreview
  POINTER = 'whatsapp_reaction_message_id'.freeze

  def self.load(conversations)
    indexed = conversations.select { |conversation| conversation.additional_attributes[POINTER].present? }.index_by(&:id)
    return {} if indexed.empty?

    messages = Message.where(conversation_id: indexed.keys, id: indexed.values.map { |conversation| conversation.additional_attributes[POINTER] })
    messages.to_h { |message| [message.conversation_id, preview(message, indexed.fetch(message.conversation_id))] }.compact
  end

  def self.preview(message, conversation)
    reaction = message.content_attributes.dig('whatsapp_reactions', 'contact')
    return if message.deleted || reaction['emoji'].blank?
    return if reaction['timestamp'] < conversation.last_message_at.to_i

    reaction.slice('emoji', 'timestamp')
  end
  private_class_method :preview
end
