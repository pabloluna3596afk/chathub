require 'rails_helper'

RSpec.describe Messages::AudioTranscriptionService, type: :service do
  let(:account) { create(:account, audio_transcriptions: true) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, account: account, conversation: conversation) }
  let(:attachment) { message.attachments.create!(account: account, file_type: :audio) }
  let(:service) { described_class.new(attachment) }

  before do
    account.enable_features!('captain_integration', 'captain_tasks')
    attachment.update!(meta: (attachment.meta || {}).merge('duration_seconds' => 10))
    attachment.file.attach(
      io: File.open(Rails.public_path.join('audio/widget/ding.mp3')),
      filename: 'voice.mp3',
      content_type: 'audio/mpeg'
    )
    # Create required installation configs
    InstallationConfig.find_or_create_by!(name: 'CAPTAIN_OPEN_AI_API_KEY') { |config| config.value = 'test-api-key' }
    InstallationConfig.find_or_create_by!(name: 'CAPTAIN_OPEN_AI_MODEL') { |config| config.value = 'gpt-4o-mini' }

    # Mock usage limits for transcription to be available
    allow(account).to receive(:usage_limits).and_return(
      {
        agents: ChatwootApp.max_limit,
        inboxes: ChatwootApp.max_limit,
        captain: { internal: { current_available: 100 } }
      }
    )
  end

  describe '#availability' do
    it 'allows a plan account whose internal bag comes from the plan without loading usage limits' do
      allow(account).to receive(:plan).and_return(instance_double(Plan, unlimited_limit?: false))
      allow(account).to receive(:plan_limit).with(:captain_internal_calls).and_return(1500)
      allow(account).to receive(:usage_limits).and_return(
        captain: { internal: { total_count: 1500, current_available: 100 } }
      )
      manual_available = service.send(:quota_details)[:error].nil?
      expect(account).not_to receive(:usage_limits)

      preview = service.availability
      expect(preview).to eq(available: manual_available, reason: nil)
    end

    it 'allows an account without a plan without loading usage limits' do
      allow(account).to receive(:plan).and_return(nil)
      allow(account).to receive(:plan_limit).with(:captain_internal_calls).and_return(nil)
      manual_available = service.send(:quota_details)[:error].nil?
      expect(account).not_to receive(:usage_limits)

      preview = service.availability
      expect(preview).to eq(available: manual_available, reason: nil)
    end

    it 'allows an account with an internal bag override without loading usage limits' do
      account.update_columns(limits: { captain_internal: 5 }) # rubocop:disable Rails/SkipsModelValidations
      allow(account).to receive(:plan).and_return(instance_double(Plan, unlimited_limit?: false))
      allow(account).to receive(:plan_limit).with(:captain_internal_calls).and_return(nil)
      allow(account).to receive(:usage_limits).and_return(
        captain: { internal: { total_count: 5, current_available: 5 } }
      )
      manual_available = service.send(:quota_details)[:error].nil?
      expect(account).not_to receive(:usage_limits)

      preview = service.availability
      expect(preview).to eq(available: manual_available, reason: nil)
    end

    it 'marks a plan account unavailable when its plan has no internal bag' do
      allow(account).to receive(:plan).and_return(instance_double(Plan, unlimited_limit?: false))
      allow(account).to receive(:plan_limit).with(:captain_internal_calls).and_return(nil)
      allow(account).to receive(:usage_limits).and_return(
        captain: { internal: { total_count: nil, current_available: 100 } }
      )
      manual_available = service.send(:quota_details)[:error].nil?
      expect(account).not_to receive(:usage_limits)

      preview = service.availability
      expect(preview).to eq(available: manual_available, reason: 'plan_unavailable')
    end

    it 'allows an unlimited plan without loading usage limits' do
      unlimited_plan = instance_double(Plan, unlimited_limit?: true)
      allow(account).to receive(:plan).and_return(unlimited_plan)
      expect(account).not_to receive(:usage_limits)

      expect(service.availability).to eq(available: true, reason: nil)
    end

    it 'marks the preview unavailable when the account administrator disabled transcription' do
      account.update!(audio_transcriptions: false)

      expect(service.availability).to eq(available: false, reason: 'account_disabled')
    end
  end

  describe '#perform' do
    context 'when the internal bag is unlimited by plan' do
      before do
        allow(account).to receive(:plan).and_return(instance_double(Plan, unlimited_limit?: true))
        allow(account).to receive(:usage_limits).and_return(
          captain: { internal: { total_count: nil, current_available: ChatwootApp.max_limit } }
        )
        allow(service).to receive(:transcribe_audio).and_return('Unlimited plan transcript')
      end

      it 'transcribes even though the usage limit total is nil' do
        expect(service.perform).to eq(
          success: true,
          transcriptions: 'Unlimited plan transcript'
        )
      end
    end

    context 'when captain_integration feature is not enabled' do
      before do
        account.disable_features!('captain_integration')
      end

      it 'returns transcription limit exceeded' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to include(error: 'plan_unavailable')
      end
    end

    context 'when captain_tasks is not enabled' do
      before { account.disable_features!('captain_tasks') }

      it 'does not contact the provider' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to include(error: 'plan_unavailable')
      end
    end

    context 'when the message is a call recording on an inbox with transcription turned off' do
      let(:channel) do
        create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      end
      let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
      let(:message) { create(:message, account: account, conversation: conversation, inbox: channel.inbox, content_type: 'voice_call') }

      before do
        channel.update!(provider_config: channel.provider_config.merge('transcription_enabled' => false))
        allow(Llm::SpeechToTextService).to receive(:new).and_return(
          instance_double(Llm::SpeechToTextService, perform: 'Voice note transcript', quota_exceeded?: false)
        )
      end

      it 'skips transcription' do
        expect(service.perform).to eq({ error: 'Transcription disabled for this inbox' })
        expect(Llm::SpeechToTextService).not_to have_received(:new)
      end

      # The setting is about call recordings; an ordinary voice note on the same inbox is untouched.
      it 'still transcribes a voice note sent by the contact' do
        message.update!(content_type: 'text')

        expect(service.perform).not_to eq({ error: 'Transcription disabled for this inbox' })
      end
    end

    context 'when transcription is successful' do
      before do
        allow(Llm::SpeechToTextService).to receive(:available_for?).and_return(true)
        allow(service).to receive(:transcribe_audio).and_return('Hello world transcription')
      end

      it 'returns successful transcription' do
        allow(Rails.logger).to receive(:info)
        result = service.perform
        expect(result).to eq({ success: true, transcriptions: 'Hello world transcription' })
        expect(Rails.logger).to have_received(:info).with('Audio transcription successful (25 chars)')
        expect(Rails.logger).not_to have_received(:info).with(include('Hello world transcription'))
      end

      it 'does not start a second transcription while a review or another request works on the same audio' do
        config = ActiveRecord::Base.connection_db_config.configuration_hash
        other = PG.connect(host: config[:host], port: config[:port], user: config[:username], password: config[:password], dbname: config[:database])
        other.exec_params('SELECT pg_advisory_lock(hashtextextended($1, 0))', ["audio/#{attachment.id}"])
        expect(service).not_to receive(:transcribe_audio)

        expect { service.perform }.to raise_error(Messages::AudioTranscriptionService::Busy)
      ensure
        other&.close
      end

      it 'reuses the saved transcript on a repeated request without opening another metered service' do
        speech_service = instance_double(Llm::SpeechToTextService, perform: 'Hello world transcription', quota_exceeded?: false)
        allow(Llm::SpeechToTextService).to receive(:new).and_return(speech_service)

        2.times { described_class.new(attachment).perform }

        expect(Llm::SpeechToTextService).to have_received(:new).once
        expect(attachment.reload.meta['transcribed_text']).to eq('Hello world transcription')
      end
    end

    context 'when automatic transcription uses duration-based usage' do
      it 'passes the same started-30-seconds unit cost to the speech service' do
        attachment.update!(meta: (attachment.meta || {}).merge('duration_seconds' => 300))
        speech_service = instance_double(Llm::SpeechToTextService, perform: 'Five-minute transcript', quota_exceeded?: false)
        expect(Llm::SpeechToTextService).to receive(:new).with(
          blob: attachment.file.blob,
          account: account,
          units: 10,
          context: {
            audio_duration_seconds: 300.0,
            conversation_id: conversation.id,
            message_id: message.id,
            usage_group_id: kind_of(String)
          }
        ).and_return(speech_service)

        result = service.perform

        expect(result).to eq({ success: true, transcriptions: 'Five-minute transcript' })
      end
    end

    it 'stops asking the provider about a silent audio after two free attempts' do
      silent = instance_double(Llm::SpeechToTextService, perform: '', quota_exceeded?: false)
      allow(Llm::SpeechToTextService).to receive(:new).and_return(silent)

      3.times { expect(service.perform).to eq(error: 'empty_transcript') }

      expect(silent).to have_received(:perform).twice
      expect(attachment.reload.meta['transcribed_text']).to be_nil
    end

    context 'when the internal AI quota is exhausted' do
      before do
        allow(account).to receive(:usage_limits).and_return(captain: { internal: { current_available: 0 } })
      end

      it 'returns the existing limit error without creating a transcription service' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to include(error: 'quota_exhausted')
      end
    end

    context 'when the audio costs more units than remain' do
      before do
        attachment.update!(meta: (attachment.meta || {}).merge('duration_seconds' => 300))
        allow(account).to receive(:usage_limits).and_return(captain: { internal: { current_available: 4 } })
      end

      it 'returns the unit cost and remaining quota without contacting the provider' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to include(
          error: 'quota_insufficient',
          quota: { units: 10, remaining: 4, reason: 'quota_insufficient' }
        )
      end
    end

    context 'when quota is exhausted after the pre-check' do
      before do
        allow(account).to receive(:usage_limits).and_return(captain: { internal: { current_available: 100 } })
        allow(Llm::SpeechToTextService).to receive(:new).and_return(
          instance_double(Llm::SpeechToTextService, perform: nil, quota_exceeded?: true)
        )
      end

      it 'returns the existing limit error shape' do
        expect(service.perform).to include(error: 'quota_exhausted')
      end
    end

    context 'when audio transcriptions are disabled' do
      before do
        account.update!(audio_transcriptions: false)
      end

      it 'rejects the request before contacting the provider' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to eq(error: 'feature_disabled')
      end
    end

    context 'when the account chose "off" on the support tasks screen' do
      before { account.update!(audio_transcription_mode: 'off') }

      it 'stops spending: no provider call and no usage recorded' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        expect(service.perform).to eq(error: 'feature_disabled')
        expect(AiUsageEvent.where(account: account)).to be_empty
        expect(service.availability).to eq(available: false, reason: 'account_disabled')
      end
    end

    context 'when the Captain assistant reads a voice note' do
      let(:service) { described_class.new(attachment, assistant: true) }

      before do
        allow(Llm::SpeechToTextService).to receive(:available_for?).and_return(true)
        allow(service).to receive(:transcribe_audio).and_return('Hola')
      end

      ['button', 'automatic', nil].each do |mode|
        it "listens when the setting for people is #{mode.inspect}" do
          account.update!(audio_transcription_mode: mode)

          expect(service.perform).to eq({ success: true, transcriptions: 'Hola' })
        end
      end

      it 'does not listen when the account turned audios off' do
        account.update!(audio_transcription_mode: 'off')

        expect(service.perform).to eq(error: 'feature_disabled')
      end
    end

    context 'when attachment already has transcribed text' do
      before do
        attachment.update!(meta: (attachment.meta || {}).merge('transcribed_text' => 'Existing transcription'))
        allow(account).to receive(:usage_limits).and_return(captain: { internal: { current_available: 0 } })
      end

      it 'returns existing transcription without calling API' do
        expect(Llm::SpeechToTextService).not_to receive(:new)

        result = service.perform
        expect(result).to eq({ success: true, transcriptions: 'Existing transcription' })
        expect(AiUsageEvent.where(account: account, feature: 'audio_transcription')).to be_empty
      end
    end

    context 'when the audio exceeds the transcription byte limit' do
      before do
        attachment.file.attach(
          io: File.open(Rails.public_path.join('audio/widget/ding.mp3')),
          filename: 'large.mp3',
          content_type: 'audio/mpeg'
        )
        allow(Llm::SpeechToTextService).to receive(:available_for?).and_return(true)
        allow(attachment.file.blob).to receive(:byte_size).and_return(Llm::SpeechToTextService::BYTE_LIMIT + 1)
      end

      it 'returns an error without transcribing' do
        expect(service).not_to receive(:transcribe_audio)
        expect(service.perform).to eq({ error: 'Audio too large for transcription' })
      end
    end
  end

  it 'returns an error instead of raising when the provider rejects a voice note' do
    allow(service).to receive(:transcribe_audio).and_raise(Faraday::BadRequestError)

    expect(service.perform).to eq(error: 'Audio rejected by the transcription API')
  end
end
