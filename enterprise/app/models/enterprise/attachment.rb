module Enterprise::Attachment
  def dashboard_data
    data = super
    return data unless audio?

    quota = Messages::AudioQuotaPreview.with_balance(self)
    data.merge(
      duration: Llm::SpeechToTextService.known_duration_seconds(self),
      transcription_quota: quota,
      audio_review: meta&.[]('audio_review'),
      audio_review_quota: quota.merge(eligible: Messages::AudioReviewService.new(self).eligible?),
      audio_work: Messages::AudioRequestService.visible_state(self),
      audio_automatic: Messages::AutomaticAudioRule.new(self).allowed?
    )
  end

  private

  def audio_transcription_quota
    Messages::AudioQuotaPreview.for(self)
  end
end
