# Per-inbox call settings kept in provider_config, shared by every channel that can place calls.
# Recording defaults on; transcription does too where the account had chosen audio transcription.
# A plain module (no ActiveSupport::Concern) so it can be included into a prepended Enterprise module.
module Concerns::CallRecordingSettings
  def recording_enabled?
    provider_config['recording_enabled'] != false
  end

  # Only reached when a recording exists, which already implies recording was on for that call.
  def transcription_enabled?
    choice = provider_config['transcription_enabled']
    # Recordings are transcribed without anyone asking, so an inbox that never chose follows an account that did.
    choice.nil? ? account.audio_transcriptions.present? : choice
  end
end
