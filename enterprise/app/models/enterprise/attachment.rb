module Enterprise::Attachment
  def dashboard_data
    data = super
    return data unless audio?

    data.merge(
      audio_review: meta&.[]('audio_review'), audio_review_quota: Messages::AudioReviewService.new(self).quota_preview,
      audio_work: Messages::AudioRequestService.visible_state(self)
    )
  end

  private

  def audio_transcription_quota
    Messages::AudioQuotaPreview.for(self).merge(units: Llm::SpeechToTextService.units_for(self))
  end
end
