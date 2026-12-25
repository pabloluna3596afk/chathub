# One account setting decides what happens with the audios customers send.
module AccountAudioTranscription
  extend ActiveSupport::Concern

  AUDIO_TRANSCRIPTION_MODES = %w[off button automatic].freeze

  included do
    store_accessor :settings, :audio_transcription_mode
    before_validation :sync_audio_transcription_settings
  end

  # Without a saved choice, only a `false` left by the former on/off switch means the account turned audios off.
  # Accounts that had it on, and those that never touched it (no value), get the button.
  def audio_transcription_mode
    settings.to_h['audio_transcription_mode'].presence || (audio_transcriptions == false ? 'off' : 'button')
  end

  def audio_transcription_enabled?
    audio_transcription_mode != 'off'
  end

  private

  # Keeps the former boolean in step for call recordings and API clients that still use it.
  def sync_audio_transcription_settings
    previous = settings_was.to_h
    mode = settings.to_h['audio_transcription_mode']

    if mode.present? && mode != previous['audio_transcription_mode']
      self.audio_transcriptions = mode != 'off'
    elsif mode.present? && audio_transcriptions != previous['audio_transcriptions']
      self.settings = settings.except('audio_transcription_mode')
    end
  end
end
