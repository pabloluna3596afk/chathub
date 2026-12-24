require 'rails_helper'

RSpec.describe Messages::AudioReviewService, type: :service do
  let(:account) { create(:account, audio_transcriptions: true) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:message) { create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming) }
  let(:attachment) { message.attachments.create!(account: account, file_type: :audio, meta: { duration_seconds: 121 }) }
  let(:service) { described_class.new(attachment) }
  let(:audio_api) { double('audio_api') } # rubocop:disable RSpec/VerifiedDoubles
  let(:review) { { 'locale' => 'en', 'lines' => [{ 'kind' => 'request', 'text' => 'Ten bags' }] } }
  let(:reviewer) { instance_double(Captain::AudioReviewService, generate: review, available?: true) }

  before do
    account.enable_features!('captain_integration', 'captain_tasks')
    put_account_on_plan(account, captain_internal_calls: 20)
    attachment.file.attach(io: File.open(Rails.root.join('spec/assets/sample.mp3')), filename: 'voice.mp3', content_type: 'audio/mpeg')
    InstallationConfig.find_or_create_by!(name: 'CAPTAIN_OPEN_AI_API_KEY') { |config| config.value = 'test-api-key' }
    allow_any_instance_of(OpenAI::Client).to receive(:audio).and_return(audio_api) # rubocop:disable RSpec/AnyInstance
    allow(audio_api).to receive(:transcribe).and_return({ 'text' => 'Deliver ten bags on Friday.' })
    allow(Captain::AudioReviewService).to receive(:new).and_return(reviewer)
    allow(reviewer).to receive(:transcript=)
  end

  it 'charges one internal action per started 30 seconds for the transcript and the summary together' do
    expect(audio_api).to receive(:transcribe).once.and_return({ 'text' => 'Deliver ten bags on Friday.' })
    expect { service.perform }.not_to change(Message, :count)

    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(5)
    expect(attachment.reload.meta).to include('audio_review' => review, 'transcribed_text' => 'Deliver ten bags on Friday.')
    expect(AiUsageReservation.count).to eq(0)
  end

  it 'does not transcribe or reserve credits without the review model API key' do
    InstallationConfig.where(name: 'CAPTAIN_OPEN_AI_API_KEY').destroy_all
    allow(Captain::AudioReviewService).to receive(:new).and_call_original
    expect(audio_api).not_to receive(:transcribe)
    expect(account).not_to receive(:reserve_captain_ai_usage!)

    expect(service.perform).to include(error: 'audio_review_failed')
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'does not transcribe when the review model denies permission' do
    allow(Captain::AudioReviewService).to receive(:new).and_call_original
    model = Captain::AudioReviewService.new(account: account, transcript: nil, locale: 'en')
    allow(model).to receive(:captain_tasks_enabled?).and_return(false)
    allow(Captain::AudioReviewService).to receive(:new).and_return(model)
    expect(audio_api).not_to receive(:transcribe)

    expect(service.perform).to include(error: 'audio_review_failed')
  end

  it 'preserves metadata saved independently while the providers respond' do
    allow(audio_api).to receive(:transcribe) do
      attachment.class.find(attachment.id).update!(meta: { 'duration_seconds' => 121, 'stt_marker' => true })
      { 'text' => 'Deliver ten bags on Friday.' }
    end
    allow(reviewer).to receive(:generate) do
      current = attachment.class.find(attachment.id)
      current.update!(meta: current.meta.merge('review_marker' => true))
      review
    end

    expect(service.perform).to include(success: true)
    expect(attachment.reload.meta).to include('stt_marker' => true, 'review_marker' => true, 'audio_review' => review)
  end

  it 'reopens the saved review without reserving or invoking either provider again' do
    expect(reviewer).to receive(:generate).once
    first = service.perform
    account.reload.current_usage_period.update!(internal_calls_consumed: 20)
    expect(account).not_to receive(:reserve_captain_ai_usage!)

    expect(described_class.new(attachment.reload).perform).to eq(first)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(20)
  end

  it 'includes reviews only in dashboard attachment payloads' do
    service.perform

    expect(attachment.reload.push_event_data).not_to include(:audio_review, :audio_review_quota)
    expect(attachment.dashboard_data).to include(audio_review: review, audio_review_quota: hash_including(eligible: true))
    expect(message.webhook_data[:attachments].first).not_to include(:audio_review, :audio_review_quota)
    expect(message.push_event_data[:attachments].first).not_to include(:audio_review, :audio_review_quota)
    expect(message.widget_push_event_data[:attachments].first).not_to include(:audio_review, :audio_review_quota)
    expect(message.dashboard_event_data[:attachments].first).to include(audio_review: review)
    expect(conversation.webhook_data[:messages].last[:attachments].first).not_to include(:audio_review, :audio_review_quota)
  end

  it 'broadcasts review metadata to agents while retaining public attachment data for contacts' do
    service.perform
    listener = ActionCableListener.instance
    allow(listener).to receive(:message_contact_inboxes).and_return([])
    allow(listener).to receive(:split_contact_tokens).and_return([['widget'], ['api']])
    calls = []
    allow(listener).to receive(:broadcast) { |*args, **options| calls << [args, options] }

    listener.send(:broadcast_message_to_agents_and_contact, account, ['agent'], 'message.updated', message.reload)

    agent_args, widget = calls.find { |args, _options| args[1] == ['agent'] }
    contact_args, = calls.find { |args, _options| args[1] == ['api'] }
    expect(agent_args[3][:attachments].first).to include(audio_review: review)
    expect(widget[:widget][:data][:attachments].first).not_to include(:audio_review, :audio_review_quota)
    expect(contact_args[3][:attachments].first).not_to include(:audio_review, :audio_review_quota)
  end

  it 'includes the summary for free when the transcript was already paid, even with no actions left' do
    attachment.update!(meta: attachment.meta.merge('transcribed_text' => 'Existing transcript', 'source' => 'voice-note'))
    account.current_usage_period.update!(internal_calls_consumed: 20)
    expect(audio_api).not_to receive(:transcribe)
    expect(account).not_to receive(:reserve_captain_ai_usage!)

    expect(attachment.dashboard_data[:audio_review_quota]).to include(units: 0, available: true, eligible: true)
    expect(service.perform).to include(success: true)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(20)
    expect(attachment.reload.meta).to include('source' => 'voice-note', 'transcribed_text' => 'Existing transcript', 'audio_review' => review)
  end

  it 'keeps the paid transcript when the summary fails and does not charge the retry' do
    allow(reviewer).to receive(:generate).and_return({ error: 'audio_review_failed' }, review)

    expect(service.perform).to include(error: 'audio_review_failed')
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(5)
    expect(attachment.reload.meta['audio_review']).to be_nil
    expect(attachment.meta['transcribed_text']).to be_present
    expect(service.perform).to include(success: true)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(5)
    expect(audio_api).to have_received(:transcribe).once
  end

  it 'refunds when transcription raises before review generation' do
    allow(audio_api).to receive(:transcribe).and_raise(Faraday::TimeoutError)
    expect(reviewer).not_to receive(:generate)

    expect { service.perform }.to raise_error(Faraday::TimeoutError)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
    expect(attachment.reload.meta['audio_review']).to be_nil
  end

  # Rack::Timeout interrupts a slow request with an Exception that is not a StandardError.
  it 'refunds when the request is cut off while the transcription responds' do
    allow(audio_api).to receive(:transcribe).and_raise(Rack::Timeout::RequestTimeoutException.new({}))

    expect { service.perform }.to raise_error(Rack::Timeout::RequestTimeoutException)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'refunds an empty transcription without saving an empty review' do
    allow(audio_api).to receive(:transcribe).and_return({ 'text' => '' })
    expect(reviewer).not_to receive(:generate)

    expect(service.perform).to include(error: 'empty_transcript')
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'limits empty transcripts to two provider attempts without charging either' do
    allow(audio_api).to receive(:transcribe).and_return({ 'text' => '' })

    3.times { expect(service.perform).to include(error: 'empty_transcript') }

    expect(audio_api).to have_received(:transcribe).twice
    expect(reviewer).not_to have_received(:generate)
    expect(attachment.reload.meta['audio_empty_attempts']).to eq(2)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'allows a subsequently saved transcript after the empty-audio limit' do
    attachment.update!(meta: attachment.meta.merge('audio_empty_attempts' => 2, 'transcribed_text' => 'Saved transcript'))
    expect(audio_api).not_to receive(:transcribe)

    expect(service.perform).to include(success: true)
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'uses the request locale for a new review' do
    expect(Captain::AudioReviewService).to receive(:new).with(hash_including(locale: 'es')).and_return(reviewer)

    I18n.with_locale(:es) { expect(service.perform).to include(success: true) }
  end

  it 'rejects insufficient internal quota without invoking providers' do
    account.current_usage_period.update!(internal_calls_consumed: 18)
    expect(audio_api).not_to receive(:transcribe)
    expect(reviewer).not_to receive(:generate)

    expect(service.perform).to include(error: 'quota_insufficient', quota: { units: 5, remaining: 2, reason: 'quota_insufficient' })
  end

  %w[captain_tasks captain_integration].each do |feature|
    it "uses the existing plan-unavailable response without #{feature}" do
      account.disable_features!(feature)
      expect(audio_api).not_to receive(:transcribe)
      expect(reviewer).not_to receive(:generate)

      expect(service.availability).to include(available: false, reason: 'plan_unavailable')
      expect(service.perform).to include(error: 'plan_unavailable')
    end
  end

  it 'honors the account transcription switch' do
    account.update!(audio_transcriptions: false)
    expect(reviewer).not_to receive(:generate)

    expect(service.availability).to include(available: false, reason: 'account_disabled')
    expect(service.perform).to include(error: 'feature_disabled')
  end

  it 'does not review outgoing or private messages' do
    message.update!(message_type: :outgoing)
    expect(service.eligible?).to be(false)
    expect(service.perform).to include(error: 'audio_review_unavailable')
    message.update!(message_type: :incoming, private: true)
    expect(service.eligible?).to be(false)
  end

  it 'rejects an active Captain assignment using the persisted conversation state' do
    assistant = create(:captain_assistant, account: account)
    conversation.update!(status: :pending, ai_assignee: assistant, assignee: nil)
    expect(service.eligible?).to be(false)
    expect(service.perform).to include(error: 'audio_review_unavailable')
    expect(account.reload.current_usage_period.internal_calls_consumed).to eq(0)
  end

  it 'rejects an active external bot and permits review after the human handoff' do
    bot = create(:agent_bot)
    conversation.update!(status: :pending, ai_assignee: bot, assignee: nil)
    expect(service.perform).to include(error: 'audio_review_unavailable')
    conversation.update!(status: :open, ai_assignee: nil)

    expect(service.perform).to include(success: true)
  end
end
