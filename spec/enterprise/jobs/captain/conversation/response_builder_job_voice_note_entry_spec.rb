require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# a voice note the engine cannot listen to (off, failed, empty, too long, no allowance) never reaches the model as silence:
# the model is told it could not listen, and the customer still gets an answer.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'voice notes from the WhatsApp webhook' do
  let(:unheard) { Captain::OpenAiMessageBuilderService::UNHEARD_AUDIO_DESCRIPTION }
  let(:audio_api) { double('audio_api') } # rubocop:disable RSpec/VerifiedDoubles

  before do
    captain_whatsapp_setup
    gx_account.enable_features!(:captain_tasks)
    put_account_on_plan(gx_account, monthly_messages: 100, captain_internal_calls: 20)
    InstallationConfig.find_or_create_by!(name: 'CAPTAIN_OPEN_AI_API_KEY') { |config| config.value = 'test-api-key' }
    allow_any_instance_of(OpenAI::Client).to receive(:audio).and_return(audio_api) # rubocop:disable RSpec/AnyInstance
    allow(audio_api).to receive(:transcribe).and_return({ 'text' => 'Quiero un turno para mañana.' })
  end

  def customer_sends_voice_note
    use_fake_model { |_history, _call| 'Claro, cuéntame por escrito qué necesitas.' }
    customer_writes('.')
    message = gx_conversation.messages.incoming.last
    message.update!(content: nil)
    message.attachments.create!(account_id: gx_account.id, file_type: :audio, meta: { duration_seconds: 45 },
                                file: { io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'v.mp3', content_type: 'audio/mpeg' })
    run_queued_jobs
  end

  def last_customer_turn
    gx_model.calls.last.reverse.find { |entry| entry[:role].to_s == 'user' }.to_s
  end

  it 'passes the real words to the model when the audio is heard' do
    customer_sends_voice_note
    expect(last_customer_turn).to include('Quiero un turno para mañana.')
    expect(public_replies.size).to eq(1)
  end

  {
    'transcription turned off for the account' => ->(spec) { spec.gx_account.update!(audio_transcription_mode: 'off') },
    'the transcription service failing' => ->(spec) { allow(spec.audio_api).to receive(:transcribe).and_raise(Faraday::ServerError) },
    'an empty transcript' => ->(spec) { allow(spec.audio_api).to receive(:transcribe).and_return({ 'text' => '' }) },
    'an audio that is too long' => ->(_spec) { stub_const('Llm::SpeechToTextService::BYTE_LIMIT', 10) },
    'an exhausted allowance' => lambda { |spec|
      spec.gx_account.current_usage_period.update!(internal_calls_consumed: 20)
    }
  }.each do |label, arrange|
    it "tells the model it could not listen and still answers the customer with #{label}" do
      instance_exec(self, &arrange)
      customer_sends_voice_note
      expect(last_customer_turn).to include('could not listen')
      expect(public_replies.pluck(:content)).to eq(['Claro, cuéntame por escrito qué necesitas.'])
      expect(meta_sends.size).to eq(1)
    end
  end

  it 'still hands the chat over with a message when the model gives nothing back for an unheard audio' do
    gx_account.update!(audio_transcription_mode: 'off')
    use_fake_model { |_history, _call| '' }
    customer_writes('.')
    message = gx_conversation.messages.incoming.last
    message.update!(content: nil)
    message.attachments.create!(account_id: gx_account.id, file_type: :audio, meta: { duration_seconds: 45 },
                                file: { io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'v.mp3', content_type: 'audio/mpeg' })
    run_queued_jobs(limit: 15)
    expect(meta_sends.size).to eq(1)
    expect(meta_sends.first[:text]).to be_present
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
