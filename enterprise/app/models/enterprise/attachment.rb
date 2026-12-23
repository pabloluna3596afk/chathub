module Enterprise::Attachment
  def dashboard_data
    data = super
    return data unless audio?

    data.merge(audio_review: meta&.[]('audio_review'), audio_review_quota: Messages::AudioReviewService.new(self).quota_preview)
  end
end
