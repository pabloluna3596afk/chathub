class Messages::AudioReviewService < Messages::AudioTranscriptionService
  EMPTY_TRANSCRIPT_LIMIT = 2

  def perform(manual: false)
    error = preflight_error(manual: manual)
    return { error: error } if error

    with_review_lock { perform_locked(manual: manual) }
  rescue Faraday::UnauthorizedError, Faraday::BadRequestError
    { error: 'audio_review_failed' }
  end

  def eligible?
    return false unless customer_audio?

    conversation = message.conversation
    !conversation.captain_attended? && !(conversation.pending? && conversation.bot_handling?)
  end

  def quota_preview
    Messages::AudioQuotaPreview.for(attachment).merge(units: quota_units, eligible: eligible?)
  end

  private

  # The session lock serializes reviews without retaining a transaction or account row lock across HTTP.
  def with_review_lock
    Attachment.connection_pool.with_connection do |connection|
      key = "audio_review/#{attachment.id}"
      connection.select_value(Attachment.sanitize_sql_array(['SELECT pg_advisory_lock(hashtextextended(?, 0))', key]))
      begin
        attachment.reload
        yield
      ensure
        connection.select_value(Attachment.sanitize_sql_array(['SELECT pg_advisory_unlock(hashtextextended(?, 0))', key]))
      end
    end
  end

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
    # Assignment can change while another agent holds the review lock.
    message.reload
    message.conversation.reload
    return { error: 'audio_review_unavailable' } unless eligible?
    return review_response(attachment.meta['audio_review']) if attachment.meta&.[]('audio_review').present?
    return { error: 'audio_review_failed' } if empty_transcript_limit_reached?

    generate_if_available(manual: manual)
  rescue Llm::KnowledgeUsage::QuotaExceeded
    details = quota_details(manual: manual)
    quota_error(details.merge(error: details[:error] || 'quota_exhausted'))
  end

  def generate_if_available(manual:)
    details = quota_details(manual: manual)
    return quota_error(details) if details[:error]
    return { error: 'audio_review_failed' } unless reviewer.available?

    with_review_usage(details[:units]) { generate_review(details[:units]) }
  end

  def reviewer
    @reviewer ||= Captain::AudioReviewService.new(
      account: account, transcript: nil, locale: I18n.locale.to_s,
      conversation_display_id: message.conversation.display_id
    )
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
    return empty_transcript_response if text.blank?

    reviewer.transcript = text
    review = reviewer.generate
    return review if review[:error]

    attachment.with_lock { attachment.update!(meta: attachment.meta.to_h.merge('audio_review' => review)) }
    message.reload.send_update_event
    review_response(review)
  end

  def update_transcription(text)
    attachment.with_lock { super }
  end

  def empty_transcript_response
    attachment.with_lock do
      attempts = attachment.meta.to_h.fetch('audio_review_empty_attempts', 0) + 1
      attachment.update!(meta: attachment.meta.to_h.merge('audio_review_empty_attempts' => attempts))
    end
    { error: 'audio_review_failed' }
  end

  def empty_transcript_limit_reached?
    attachment.meta&.[]('transcribed_text').blank? && attachment.meta.to_h.fetch('audio_review_empty_attempts', 0) >= EMPTY_TRANSCRIPT_LIMIT
  end

  def review_response(review)
    { success: true, review: review, transcriptions: attachment.meta['transcribed_text'] }
  end
end
