require 'rails_helper'

RSpec.describe AccountAudioTranscription do
  let(:account) { create(:account) }

  def reloaded
    Account.find(account.id)
  end

  it 'offers the button to new accounts and to those that never touched the setting' do
    expect(account.settings).not_to include('audio_transcription_mode', 'audio_transcriptions')
    expect(account.audio_transcription_mode).to eq('button')
    account.update!(audio_transcriptions: nil)
    expect(reloaded.audio_transcription_mode).to eq('button')
  end

  it 'reads the former switch without changing stored data' do
    account.update!(audio_transcriptions: true)
    expect(reloaded.audio_transcription_mode).to eq('button')
    account.update!(audio_transcriptions: false)
    expect(reloaded.audio_transcription_mode).to eq('off')
    expect(reloaded).not_to be_audio_transcription_enabled
    expect(reloaded.settings).not_to include('audio_transcription_mode')
  end

  it 'keeps the former switch in step with the choice' do
    { 'automatic' => true, 'off' => false, 'button' => true }.each do |mode, enabled|
      account.update!(audio_transcription_mode: mode)
      expect(reloaded).to have_attributes(audio_transcription_mode: mode, audio_transcriptions: enabled)
    end
  end

  it 'still obeys an API client that only knows the former switch' do
    account.update!(audio_transcription_mode: 'automatic')
    account.update!(audio_transcriptions: false)
    expect(reloaded.audio_transcription_mode).to eq('off')
  end

  it 'rejects unknown choices' do
    account.audio_transcription_mode = 'always'
    expect(account).not_to be_valid
  end

  it 'tells the dashboard the effective choice' do
    expect(account.settings_for_api).to include('audio_transcription_mode' => 'button')
  end
end
