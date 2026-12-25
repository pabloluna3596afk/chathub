class Messages::AudioRequestJob < ApplicationJob
  queue_as :medium

  # Another transcription or review of the same audio is running: wait for it and reuse its transcript.
  retry_on Messages::AudioTranscriptionService::Busy, wait: 5.seconds, attempts: 120 do |job, _error|
    attachment_id, kind, request_id = job.arguments
    attachment = Attachment.find_by(id: attachment_id)
    Messages::AudioRequestService.new(attachment, kind).finish(request_id, { error: 'audio_busy' }) if attachment
  end

  def perform(attachment_id, kind, request_id, locale)
    attachment = Attachment.find_by(id: attachment_id)
    return if attachment.blank?

    request = Messages::AudioRequestService.new(attachment, kind)
    return unless request.current?(request_id)

    request.finish(request_id, result_of(request, attachment, locale))
  end

  private

  def result_of(request, attachment, locale)
    I18n.with_locale(locale) { request.run }
  rescue Messages::AudioTranscriptionService::Busy
    raise
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: attachment.account).capture_exception
    { error: 'audio_request_failed' }
  end
end
