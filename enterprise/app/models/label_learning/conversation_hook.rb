# The single point where the learning meets the app: included once from Enterprise::Concerns::Conversation. When the
# labels of a conversation change by a person's hand, a job is queued. The request itself only checks two cheap facts.
module LabelLearning::ConversationHook
  extend ActiveSupport::Concern

  included do
    # Labels a new conversation inherits from its contact are saved by the same object right after creation, possibly
    # inside an agent's request; they are not the team's criterion.
    after_create { @label_learning_skip = true }
    after_commit :queue_label_learning, on: :update, if: :saved_change_to_label_list?
  end

  private

  def queue_label_learning
    return if @label_learning_skip
    return unless LabelLearning::Eligibility.team_change? && account.feature_enabled?('captain_integration')

    LabelLearning::LearnJob.perform_later(id)
  rescue StandardError => e
    Rails.logger.error "[LabelLearning] could not queue conversation_id=#{id} error=#{e.class}"
  end
end
