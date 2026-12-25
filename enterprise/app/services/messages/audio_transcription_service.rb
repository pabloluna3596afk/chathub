# Each audio is paid for once, when its transcript is saved; from then on the text and the summary are free.
class Messages::AudioTranscriptionService
  # Someone else is already working on this audio.
  class Busy < StandardError; end

  ASSISTANT_LOCK_WAIT = 14.seconds
  # Silent audios are never charged, so they cannot be retried forever.
  EMPTY_TRANSCRIPT_LIMIT = 2

  attr_reader :attachment, :message, :account

  # assistant: true is the Captain assistant reading a customer's voice note to answer: it waits for
  # another process working on the same audio instead of leaving it for later.
  def initialize(attachment, assistant: false)
    @attachment = attachment
    @assistant = assistant
    @message = attachment.message
    @account = message&.account
  end

  def perform
    error = preflight_error
    return { error: error } if error

    with_audio_lock { perform_locked }
  rescue Faraday::UnauthorizedError
    Rails.logger.warn('Skipping audio transcription: OpenAI configuration is invalid or disabled (401 Unauthorized).')
    { error: 'OpenAI configuration is invalid or disabled (401)' }
  rescue Faraday::BadRequestError => e
    Rails.logger.warn("Skipping audio transcription for attachment #{attachment.id}: rejected with #{e.response&.dig(:status)}")
    { error: 'Audio rejected by the transcription API' }
  end

  # Everything a request can answer without waiting for a provider: a refusal or the saved result.
  def immediate_result
    recover_reservation
    error = preflight_error
    return { error: error } if error

    saved_result || refusal(quota_details)
  end

  def recover_reservation
    with_audio_lock { nil }
  rescue Busy
    # The owner of the session lock can still settle its reservation.
    nil
  end

  def availability
    return { available: false, reason: 'account_disabled' } unless account.audio_transcription_enabled?

    enabled = account.feature_enabled?('captain_integration') && account.feature_enabled?('captain_tasks') &&
              internal_bag_available_for_preview?
    { available: enabled, reason: enabled ? nil : 'plan_unavailable' }
  end

  def quota_units
    saved_text.present? ? 0 : Llm::SpeechToTextService.units_for(attachment)
  end

  private

  # Transcribing and reviewing share this session lock, so one audio is never transcribed twice at once.
  # It keeps no transaction or row lock open while the provider answers.
  def with_audio_lock
    Attachment.connection_pool.with_connection do |connection|
      key = Attachment.sanitize_sql_array(['hashtextextended(?, 0)', "audio/#{attachment.id}"])
      return { error: 'audio_busy' } unless acquire_audio_lock(connection, key)

      begin
        attachment.reload
        release_orphaned_reservation
        yield
      ensure
        connection.uncached { connection.select_value("SELECT pg_advisory_unlock(#{key})") }
      end
    end
  end

  def acquire_audio_lock(connection, key)
    deadline = ASSISTANT_LOCK_WAIT.from_now
    until connection.uncached { connection.select_value("SELECT pg_try_advisory_lock(#{key})") }
      raise Busy unless @assistant
      return false if Time.current >= deadline

      sleep 0.5
    end
    true
  end

  # Only the session lock proves that a reservation no longer has a live owner.
  def release_orphaned_reservation
    leftover = attachment.meta&.[]('audio_reservation_id')
    return unless leftover

    account.release_captain_ai_usage!(bucket: :internal, reservation_id: leftover)
    attachment.with_lock { attachment.update!(meta: attachment.meta.except('audio_reservation_id')) }
  end

  def next_reservation_id
    SecureRandom.uuid.tap { |id| merge_meta('audio_reservation_id' => id) }
  end

  def merge_meta(values)
    attachment.with_lock { attachment.update!(meta: attachment.meta.to_h.merge(values)) }
  end

  def saved_text
    attachment.meta&.[]('transcribed_text')
  end

  def preflight_error
    return 'Message not found' if message.blank?
    return 'feature_disabled' unless account.audio_transcription_enabled?
    return 'Transcription disabled for this inbox' if call_recording_transcription_disabled?
    return 'Audio too large for transcription' if Llm::SpeechToTextService.too_large?(attachment.file&.blob)
  end

  def perform_locked
    result = saved_result
    return result if result

    details = quota_details
    refusal(details) || transcription_response(transcribe_audio(details[:units]))
  end

  def saved_result
    return transcription_response(saved_text) if saved_text.present?

    { error: 'empty_transcript' } if attachment.meta.to_h.fetch('audio_empty_attempts', 0) >= EMPTY_TRANSCRIPT_LIMIT
  end

  def refusal(details)
    quota_error(details) if details[:error]
  end

  def transcription_response(transcriptions)
    return transcriptions if transcriptions.is_a?(Hash)

    Rails.logger.info "Audio transcription successful (#{transcriptions.to_s.length} chars)"
    { success: true, transcriptions: transcriptions }
  end

  # Call recordings honour the inbox's "Transcribe recordings" setting; ordinary voice notes don't.
  def call_recording_transcription_disabled?
    message.voice_call? && !message.inbox.channel.transcription_enabled?
  end

  def transcribe_audio(units)
    service = Llm::SpeechToTextService.new(
      blob: attachment.file.blob, account: account, units: units,
      context: {
        audio_duration_seconds: Llm::SpeechToTextService.duration_seconds(attachment),
        conversation_id: message.conversation_id, message_id: message.id, usage_group_id: usage_group_id
      }
    )
    transcribed_text = service.perform(reservation_id: next_reservation_id)
    if service.quota_exceeded?
      details = quota_details
      return quota_error(details[:error] ? details : details.merge(error: 'quota_exhausted'))
    end
    return empty_transcript_response if transcribed_text.blank?

    update_transcription(transcribed_text)
    transcribed_text
  end

  # The transcript and the summary of one audio show up as a single operation in the usage breakdown.
  def usage_group_id
    Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "audio/#{attachment.id}")
  end

  def empty_transcript_response
    attachment.with_lock do
      attempts = attachment.meta.to_h.fetch('audio_empty_attempts', 0) + 1
      attachment.update!(meta: attachment.meta.to_h.merge('audio_empty_attempts' => attempts))
    end
    { error: 'empty_transcript' }
  end

  def quota_error(details)
    { error: details[:error], quota: details.slice(:units, :remaining).merge(reason: details[:error]) }
  end

  def quota_details
    internal_limits = account.usage_limits.dig(:captain, :internal)
    remaining = internal_limits[:current_available].to_i
    units = quota_units
    enabled = account.feature_enabled?('captain_integration') && account.feature_enabled?('captain_tasks')
    enabled &&= internal_bag_available?(internal_limits)
    { error: quota_error_reason(enabled, remaining, units), units: units, remaining: remaining }
  end

  def internal_bag_available?(internal_limits)
    account.plan.blank? || account.plan.unlimited_limit?(:captain_internal_calls) ||
      internal_limits[:total_count].present?
  end

  def internal_bag_available_for_preview?
    return true if account.plan&.unlimited_limit?(:captain_internal_calls)

    configured_limit = (account[:limits] || {})['captain_internal'] || account.plan_limit(:captain_internal_calls)
    account.plan.blank? || configured_limit.present?
  end

  def quota_error_reason(enabled, remaining, units)
    return 'plan_unavailable' unless enabled
    return if units.zero?
    return 'quota_exhausted' if remaining <= 0
    return 'quota_insufficient' if remaining < units
  end

  def update_transcription(transcribed_text)
    merge_meta('transcribed_text' => transcribed_text)
    message.reload.send_update_event

    return unless ChatwootApp.advanced_search_allowed?

    message.reindex
  end
end
