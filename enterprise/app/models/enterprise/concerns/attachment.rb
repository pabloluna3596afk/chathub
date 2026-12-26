module Enterprise::Concerns::Attachment
  extend ActiveSupport::Concern

  included do
    after_create_commit :enqueue_call_recording_transcription
    # Broadcast the message update so the FE bubble picks up the new audio
    # attachment immediately. Without this, the FE has to wait for a page refresh.
    after_create_commit :broadcast_message_update_for_audio
  end

  private

  # A customer's audio costs nothing when it arrives. Only call recordings are transcribed on their own,
  # as their inbox setting says (AudioTranscriptionService checks it).
  def enqueue_call_recording_transcription
    return unless file_type.to_sym == :audio && message&.voice_call? && account.audio_transcription_enabled?
    return if @audio_transcription_enqueued

    @audio_transcription_enqueued = true
    # No file.attached? guard: some paths save the Attachment before attaching the blob.
    # AudioTranscriptionJob retries on ActiveStorage::FileNotFoundError to ride out that race.
    Messages::AudioTranscriptionJob.perform_later(id)
  end

  def broadcast_message_update_for_audio
    return unless file_type.to_sym == :audio
    return unless message
    # Without an attached file, the message serializer's audio_metadata path
    # dereferences `file.metadata[:width]` on nil and raises. The pre-attach
    # broadcast wouldn't carry useful audio info anyway — skip until upload completes.
    return unless file.attached?

    message.reload.send_update_event
  end
end
