# The customer owes the reply when the last public message (nudges aside) is Captain's.
class Captain::Conversation::Turn
  SCAN = 10

  def self.last_message(conversation)
    conversation.messages.where(private: false, message_type: %i[incoming outgoing])
                .reorder(created_at: :desc, id: :desc).limit(SCAN)
                .find { |message| message.content_attributes.to_h['captain_followup'] != 'nudge' }
  end

  def self.awaiting_customer?(conversation, assistant)
    message = last_message(conversation)
    return false if no_customer_reply_expected?(conversation, message)

    message.present? && message.outgoing? && message.sender_type == 'Captain::Assistant' && message.sender_id == assistant.id
  end

  # The customer's last message when neither Captain nor a person has replied to it. An automatic message is not a reply.
  def self.unanswered_message(conversation)
    message = conversation.messages.captain_response_triggering.where(private: false).reorder(id: :desc).first
    return unless message

    replies = conversation.messages.outgoing.where(private: false).not_automated
    message unless replies.exists?(['messages.id > ?', message.id])
  end

  def self.no_customer_reply_expected?(conversation, message)
    signal = conversation.additional_attributes[Captain::Conversation::CompletionSignal::KEY]
    signal && signal['reply_id'] == message&.id && signal['expects_customer_reply'] == false
  end
end
