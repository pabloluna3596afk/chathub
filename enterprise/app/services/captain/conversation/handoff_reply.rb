# What the customer hears when Captain hands the conversation over: the inbox's out-of-office
# message when it applies, otherwise the assistant's handoff message. Never both.
# When the assistant also has something the customer still needs to hear (the answer to a pending question, a short
# apology), it leads the same message and the handoff phrase follows in its own paragraph. The handoff tool hands that
# text over through .stash; the reply job takes it with .take when it delivers the message.
class Captain::Conversation::HandoffReply
  REPLY_TTL = 10.minutes.to_i

  attr_reader :message

  class << self
    def stash(conversation, text, responding_to: nil)
      key = redis_key(conversation)
      return Redis::Alfred.delete(key) if text.blank?

      Redis::Alfred.setex(key, { 'responding_to' => responding_to, 'text' => text }.to_json, REPLY_TTL)
    end

    # The text for this turn, once. A text stashed for another customer message (a discarded run) is dropped.
    def take(conversation, responding_to: nil)
      raw = Redis::Alfred.get(redis_key(conversation))
      return if raw.blank?

      Redis::Alfred.delete(redis_key(conversation))
      payload = JSON.parse(raw)
      payload['text'].presence if payload['responding_to'] == responding_to
    end

    private

    def redis_key(conversation)
      format(Redis::RedisKeys::CAPTAIN_HANDOFF_REPLY, conversation_id: conversation.id)
    end
  end

  def initialize(conversation, assistant, fallback: nil, answer: nil)
    @conversation = conversation
    @assistant = assistant
    @fallback = fallback
    @answer = answer.to_s.strip.presence
  end

  def perform
    started_at = Time.current
    inbox = @conversation.inbox
    if @conversation.campaign.blank? && inbox.out_of_office? && inbox.out_of_office_message.present?
      content = with_answer(inbox.out_of_office_message, resolved(inbox.out_of_office_message))
      ::MessageTemplates::Template::OutOfOffice.perform_if_applicable(@conversation, prefix: answer_for(inbox.out_of_office_message))
      @message = @conversation.messages.template.where(content: content, created_at: started_at..).last
      return :out_of_office if @message
    end

    send_handoff_message
  end

  private

  # The answer only leads the message when the whole text still fits the channel.
  def answer_for(text)
    return if @answer.blank? || @answer.include?(text)

    limit = Captain::MessageLengthLimit.for(@conversation)
    return if limit && "#{@answer}\n\n#{text}".length > limit

    @answer
  end

  # Only the written message is a template: the answer leads the text as it was generated.
  def with_answer(text, resolved_text = text)
    answer = answer_for(text)
    answer ? "#{answer}\n\n#{resolved_text}" : resolved_text
  end

  # The same rendering Message's Liquidable callback applies to a written message.
  def resolved(content)
    template = Message.new(conversation: @conversation, message_type: :template, content: content,
                           account_id: @conversation.account_id, inbox_id: @conversation.inbox_id)
    Variables::Resolver.new(drops: Variables::ContextFactory.for_message(template)).render(content, protect_code: true)
  rescue Liquid::Error
    content
  end

  def send_handoff_message
    handoff_text = @assistant.config['handoff_message'].presence || @fallback
    content = handoff_text.present? ? with_answer(handoff_text, resolved(handoff_text)) : @answer
    return if content.blank?

    @message = @conversation.messages.create!(
      message_type: :outgoing, account_id: @conversation.account_id, inbox_id: @conversation.inbox_id,
      sender: @assistant, content: content, preserve_waiting_since: !@conversation.pending?,
      &:variables_resolved!
    )
    :handoff_message
  end
end
