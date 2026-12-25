# Whether an audio may be transcribed only because an agent is looking at it. The dashboard decides when the
# audio has been on screen long enough; everything that protects the account's money is decided here.
class Messages::AutomaticAudioRule
  MAX_SECONDS = 60
  # A day covers the conversations a team is working on; scrolling through older history must cost nothing.
  MAX_AGE = 24.hours

  def initialize(attachment)
    @attachment = attachment
    @message = attachment.message
  end

  def allowed?
    return false unless @message && @message.account.audio_transcription_mode == 'automatic'

    being_attended? && short? && never_tried? && affordable?
  end

  private

  def being_attended?
    @message.created_at >= MAX_AGE.ago && !@message.conversation.resolved? && Messages::AudioReviewService.new(@attachment).eligible?
  end

  def short?
    seconds = Llm::SpeechToTextService.known_duration_seconds(@attachment)
    seconds.present? && seconds <= MAX_SECONDS
  end

  # After a failure or a silent audio only a person can ask again; reopening the chat must not repeat the work.
  def never_tried?
    meta = @attachment.meta.to_h
    meta['transcribed_text'].blank? && meta['audio_empty_attempts'].blank? && meta.dig('audio_work', 'transcription', 'status') != 'failed'
  end

  def affordable?
    Messages::AudioQuotaPreview.with_balance(@attachment)[:available] && !Messages::AudioQuotaPreview.low_balance?(@attachment)
  end
end
