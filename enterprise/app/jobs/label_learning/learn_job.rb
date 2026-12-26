# Low-priority, fire-and-forget. It never raises: a failure here must not retry forever nor touch the labelling that
# triggered it. Provider failures are handled (and rate-limited) inside the learner.
class LabelLearning::LearnJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    return unless conversation

    LabelLearning::Learner.new(conversation).call
  rescue StandardError => e
    Rails.logger.error "[LabelLearning] job failed conversation_id=#{conversation_id} error=#{e.class}"
  end
end
