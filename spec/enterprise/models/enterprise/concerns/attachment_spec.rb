require 'rails_helper'

RSpec.describe Attachment do
  it 'spends nothing when a customer sends a voice note' do
    conversation = create(:conversation, waiting_since: nil)
    message = conversation.messages.build(account: conversation.account, inbox: conversation.inbox,
                                          sender: conversation.contact, message_type: :incoming, content: nil)
    message.attachments.new(
      account_id: conversation.account_id, file_type: :audio,
      file: { io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'voice.ogg', content_type: 'audio/ogg' }
    )

    expect { message.save! }.not_to have_enqueued_job(Messages::AudioTranscriptionJob)
  end

  describe 'call recordings' do
    let(:account) { create(:account) }
    let(:message) { create(:message, account: account, content_type: 'voice_call') }

    it 'transcribes them on their own unless the account turned audios off' do
      expect { message.attachments.create!(account: account, file_type: :audio) }.to have_enqueued_job(Messages::AudioTranscriptionJob).once
    end

    it 'leaves them alone with audios off' do
      account.update!(audio_transcription_mode: 'off')
      expect { message.attachments.create!(account: account, file_type: :audio) }.not_to have_enqueued_job(Messages::AudioTranscriptionJob)
    end

    it 'does not start paying for calls in accounts and inboxes that never chose it' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      expect(channel.transcription_enabled?).to be(false)
      account.update!(audio_transcriptions: true)
      expect(channel.transcription_enabled?).to be(true)
      channel.provider_config = channel.provider_config.merge('transcription_enabled' => false)
      expect(channel.transcription_enabled?).to be(false)
      account.update!(audio_transcriptions: nil)
      channel.provider_config = channel.provider_config.merge('transcription_enabled' => true)
      expect(channel.transcription_enabled?).to be(true)
    end
  end
end
