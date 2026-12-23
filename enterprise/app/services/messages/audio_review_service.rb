class Messages::AudioReviewService < Messages::AudioTranscriptionService
  def eligible?
    return false unless customer_audio?

    conversation = message.conversation
    !conversation.captain_attended? && !(conversation.pending? && conversation.bot_handling?)
  end

  def quota_preview
    super.merge(eligible: eligible?)
  end

  private

  def customer_audio?
    message&.incoming? && message.sender_type == 'Contact' && !message.private? && !message.deleted && !message.voice_call?
  end

  def quota_units
    Llm::UnitCosts.audio_review_units(
      Llm::SpeechToTextService.duration_seconds(attachment),
      transcribed: attachment.meta&.[]('transcribed_text').present?
    )
  end

  def perform_locked(manual:)
    # Assignment can change while another agent holds the attachment lock.
    message.reload
    message.conversation.reload
    return { error: 'audio_review_unavailable' } unless eligible?
    return review_response(attachment.meta['audio_review']) if attachment.meta&.[]('audio_review').present?

    details = quota_details(manual: manual)
    return quota_error(details) if details[:error]

    with_review_usage(details[:units]) { generate_review(details[:units]) }
  rescue Llm::KnowledgeUsage::QuotaExceeded
    details = quota_details(manual: manual)
    quota_error(details.merge(error: details[:error] || 'quota_exhausted'))
  end

  def with_review_usage(units, &)
    Llm::KnowledgeUsage.with_reserved(
      account: account, feature: 'audio_review', units: units,
      context: { conversation_id: message.conversation_id, message_id: message.id, required_gate: 'captain_tasks' }, &
    )
  end

  def generate_review(units)
    text = attachment.meta&.[]('transcribed_text').presence || transcribe_audio(units, included: true)
    return text if text.is_a?(Hash)
    return { error: 'audio_review_failed' } if text.blank?

    review = Captain::AudioReviewService.new(
      account: account, transcript: text, locale: I18n.locale.to_s,
      conversation_display_id: message.conversation.display_id
    ).generate
    return review if review[:error]

    attachment.update!(meta: (attachment.meta || {}).merge('audio_review' => review))
    message.reload.send_update_event
    review_response(review)
  end

  def review_response(review)
    { success: true, review: review, transcriptions: attachment.meta['transcribed_text'] }
  end
end
