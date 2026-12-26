# Hands a manual transcription or review to a background job and keeps its state in the attachment,
# because a long recording outlives the time limit of a web request.
class Messages::AudioRequestService
  SERVICES = { 'transcription' => 'Messages::AudioTranscriptionService', 'review' => 'Messages::AudioReviewService' }.freeze
  # A job that died without reporting back stops blocking new requests after this long.
  STALE_AFTER = 15.minutes

  def self.visible_state(attachment)
    attachment.meta.to_h.fetch('audio_work', {}).reject { |_kind, work| stale?(work) }
              .transform_values { |work| work.slice('id', 'status', 'quota', 'started_at', 'automatic') }
  end

  def self.stale?(work)
    work['status'] == 'processing' && work['started_at'].to_i <= STALE_AFTER.ago.to_i
  end

  def initialize(attachment, kind)
    @attachment = attachment
    @kind = kind
    @service = SERVICES.fetch(kind).constantize.new(attachment)
  end

  # automatic: nobody asked for it, the audio is just on an agent's screen.
  def enqueue(automatic: false)
    result = @service.immediate_result
    return result if result
    return { error: 'automatic_not_allowed' } if automatic && !Messages::AutomaticAudioRule.new(@attachment).allowed?

    request_id, started = claim(automatic)
    start_job(request_id) if started
    { status: 'processing', request_id: request_id, started_at: works[@kind]['started_at'] }
  end

  def run
    @service.perform
  end

  def current?(request_id)
    work = works[@kind]
    work.present? && work['id'] == request_id && work['status'] == 'processing'
  end

  # The service already announced a saved result; only a failure still has to reach the agent.
  def finish(request_id, result)
    return unless close(request_id, result)

    @attachment.message.reload.send_update_event if result[:error]
  end

  private

  def works
    @attachment.meta.to_h.fetch('audio_work', {})
  end

  def claim(automatic)
    @attachment.with_lock do
      work = works[@kind]
      next [work['id'], false] if work && work['status'] == 'processing' && !self.class.stale?(work)

      request_id = SecureRandom.uuid
      save_work({ 'id' => request_id, 'status' => 'processing', 'started_at' => Time.current.to_i, 'automatic' => automatic.presence }.compact)
      [request_id, true]
    end
  end

  def start_job(request_id)
    Messages::AudioRequestJob.perform_later(@attachment.id, @kind, request_id, I18n.locale.to_s)
  rescue StandardError
    close(request_id, {})
    raise
  end

  def close(request_id, result)
    @attachment.with_lock do
      next false unless current?(request_id)

      save_work(result[:error] ? { 'id' => request_id, 'status' => 'failed', 'quota' => result[:quota] }.compact : nil)
      true
    end
  end

  def save_work(work)
    remaining = works.merge(@kind => work).compact
    meta = @attachment.meta.to_h.except('audio_work')
    @attachment.update!(meta: remaining.empty? ? meta : meta.merge('audio_work' => remaining))
  end
end
