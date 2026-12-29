class Opportunities::BoardMessageLoader
  def self.load(account:, conversation_ids:)
    messages = Message.where(account_id: account.id, conversation_id: conversation_ids.compact).chat
                      .select('DISTINCT ON (conversation_id) id, conversation_id, content, created_at, message_type, sender_type, sender_id')
                      .includes(:sender, :attachments)
                      .reorder(:conversation_id, created_at: :desc, id: :desc)
    messages.to_h do |message|
      author = if message.incoming?
                 'contact'
               elsif %w[AgentBot Captain::Assistant].include?(message.sender_type)
                 'ai'
               else
                 'agent'
               end
      [message.conversation_id, { content: message.content, created_at: message.created_at.to_i, incoming: message.incoming?,
                                  author: author, author_name: message.sender&.name,
                                  attachments: message.attachments.map { |attachment| { file_type: attachment.file_type } } }]
    end
  end
end
