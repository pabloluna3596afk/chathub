# Low-priority and fire-and-forget, like the learning. It never raises: a failure here must not retry forever nor touch
# the message that triggered it.
class LabelLearning::SuggestJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    return unless conversation

    LabelLearning::Suggester.new(conversation).call
  rescue StandardError => e
    Rails.logger.error "[LabelLearning] suggestion job failed conversation_id=#{conversation_id} error=#{e.class}"
  end
end
