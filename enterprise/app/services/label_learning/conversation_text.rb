# What the customer wrote, cut like in the measurement. Only incoming public messages: the team's replies and private
# notes are not read. The text is used for the vector and then dropped; it is never stored.
class LabelLearning::ConversationText
  def initialize(conversation)
    @conversation = conversation
  end

  def call
    rules = LabelLearning::Rules
    parts = @conversation.messages.incoming.where(private: false).where.not(content: [nil, ''])
                         .order(:id).limit(rules::MAX_MESSAGES).pluck(:content)
    text = parts.map { |part| part.to_s[0, rules::MAX_MESSAGE_CHARS] }.join("\n").strip[0, rules::MAX_TEXT_CHARS]
    text if text.to_s.length >= rules::MIN_TEXT_CHARS
  end
end
