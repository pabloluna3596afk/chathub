# Adds a short summary to a customer's audio. The price of the transcript already includes it.
class Messages::AudioReviewService < Messages::AudioTranscriptionService
  def eligible?
    return false unless customer_audio?

    conversation = message.conversation
    !conversation.captain_attended? && !(conversation.pending? && conversation.bot_handling?)
  end

  private

  def customer_audio?
    message&.incoming? && message.sender_type == 'Contact' && !message.private? && !message.deleted && !message.voice_call?
  end

  def perform_locked
    # Assignment can change while another agent holds the review lock.
    message.reload
    message.conversation.reload
    saved_result || transcribe_and_review
  end

  def saved_result
    return { error: 'audio_review_unavailable' } unless eligible?
    return review_response(attachment.meta['audio_review']) if attachment.meta&.[]('audio_review').present?

    super if saved_text.blank?
  end

  def refusal(details)
    super || ({ error: 'audio_review_failed' } unless reviewer.available?)
  end

  def transcribe_and_review
    details = quota_details
    refused = refusal(details)
    return refused if refused

    text = saved_text.presence || transcribe_audio(details[:units])
    text.is_a?(Hash) ? text : generate_review(text)
  end

  def reviewer
    @reviewer ||= Captain::AudioReviewService.new(
      account: account, transcript: nil, locale: I18n.locale.to_s,
      conversation_display_id: message.conversation.display_id
    )
  end

  def generate_review(text)
    reviewer.transcript = text
    review = with_included_usage { reviewer.generate }
    return review if review[:error]

    merge_meta('audio_review' => review)
    message.reload.send_update_event
    review_response(review)
  end

  def with_included_usage(&)
    Llm::UsageContext.with(
      account: account, feature: 'audio_review', units: 0, usage_group_id: usage_group_id,
      context: { conversation_id: message.conversation_id, message_id: message.id, required_gate: 'captain_tasks' }, &
    )
  end

  def review_response(review)
    { success: true, review: review, transcriptions: saved_text }
  end
end
