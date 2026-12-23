class Opportunities::BoardMessageLoader
  def self.load(account:, conversation_ids:)
    messages = Message.where(account_id: account.id, conversation_id: conversation_ids.compact).chat
                      .select('DISTINCT ON (conversation_id) conversation_id, content, created_at, message_type')
                      .reorder(:conversation_id, created_at: :desc, id: :desc)
    messages.to_h do |message|
      [message.conversation_id, { content: message.content, created_at: message.created_at.to_i, incoming: message.incoming? }]
    end
  end
end
