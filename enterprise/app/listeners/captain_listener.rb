class CaptainListener < BaseListener
  include ::Events::Types

  def message_updated(event)
    message = event.data[:message]
    return unless message.input_csat?

    response = CsatSurveyResponse.find_by(message: message)
    return unless response

    tracker(message.conversation).record_csat(response: response)
  end

  # A customer message may start the proposal of a label for the chat. Two cheap checks here; the work, if any, is a
  # low-priority job. With the account switch off this returns before anything else is read.
  def message_created(event)
    message = event.data[:message]
    return unless message.incoming? && !message.private?

    conversation = message.conversation
    return unless conversation.account.label_suggestions_on?
    return unless LabelLearning::Suggester.work_to_do?(conversation)

    LabelLearning::SuggestJob.perform_later(conversation.id)
  rescue StandardError => e
    Rails.logger.error "[LabelLearning] could not queue suggestion message_id=#{message&.id} error=#{e.class}"
  end

  def conversation_resolved(event)
    conversation = extract_conversation_and_account(event)[0]
    tracker(conversation).record_resolution(at: event.timestamp)

    assistant = conversation.inbox.captain_assistant

    return unless conversation.inbox.captain_active?

    Captain::Llm::ContactNotesService.new(assistant, conversation).generate_and_update_notes if assistant.config['feature_memory'].present?
    Captain::Llm::ConversationFaqJob.perform_later(conversation, assistant) if assistant.config['feature_faq'].present?
  end

  private

  def tracker(conversation)
    Captain::ConversationOutcomeTracker.new(conversation: conversation)
  end
end
