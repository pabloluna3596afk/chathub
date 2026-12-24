require 'rails_helper'

RSpec.describe Messages::AudioRequestJob do
  let(:account) { create(:account, audio_transcriptions: true) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:message) { create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming) }
  let(:attachment) do
    message.attachments.create!(account: account, file_type: :audio, meta: { duration_seconds: 121 },
                                file: { io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'voice.mp3', content_type: 'audio/mpeg' })
  end
  let(:audio_api) { double('audio_api') } # rubocop:disable RSpec/VerifiedDoubles
  let(:review) { { 'locale' => 'en', 'lines' => [{ 'kind' => 'request', 'text' => 'Ten bags' }] } }
  let(:reviewer) { instance_double(Captain::AudioReviewService, generate: review, available?: true, 'transcript=': nil) }

  before do
    account.enable_features!('captain_integration', 'captain_tasks')
    put_account_on_plan(account, captain_internal_calls: 20)
    InstallationConfig.find_or_create_by!(name: 'CAPTAIN_OPEN_AI_API_KEY') { |config| config.value = 'test-api-key' }
    attachment
    clear_enqueued_jobs
    allow(Captain::AudioReviewService).to receive(:new).and_return(reviewer)
    allow_any_instance_of(OpenAI::Client).to receive(:audio).and_return(audio_api) # rubocop:disable RSpec/AnyInstance
    allow(audio_api).to receive(:transcribe).and_return({ 'text' => 'Ten bags please.' })
  end

  def request(kind)
    Messages::AudioRequestService.new(Attachment.find(attachment.id), kind).enqueue
  end

  def work
    attachment.reload.dashboard_data[:audio_work]
  end

  def consumed
    account.reload.current_usage_period.internal_calls_consumed
  end

  def another_session
    config = ActiveRecord::Base.connection_db_config.configuration_hash
    connection = PG.connect(host: config[:host], port: config[:port], user: config[:username], password: config[:password], dbname: config[:database])
    yield connection
  ensure
    connection&.close
  end

  it 'answers at once with a visible state and leaves the provider to the background' do
    result = request('transcription')

    expect(audio_api).not_to have_received(:transcribe)
    expect(result).to include(status: 'processing')
    expect(work).to eq('transcription' => { 'id' => result[:request_id], 'status' => 'processing', 'started_at' => result[:started_at] })
    expect(message.reload.push_event_data[:attachments].first).not_to include(:audio_work)

    perform_enqueued_jobs(only: described_class)
    expect(attachment.reload.meta['transcribed_text']).to eq('Ten bags please.')
    expect(work).to eq({})
    expect(consumed).to eq(5)
  end

  it 'joins a request already in progress instead of starting and charging another' do
    first = request('transcription')
    expect(request('transcription')).to eq(first)
    expect(enqueued_jobs.count { |job| job['job_class'] == described_class.name }).to eq(1)

    perform_enqueued_jobs(only: described_class)
    expect(audio_api).to have_received(:transcribe).once
    expect(consumed).to eq(5)
  end

  it 'transcribes and charges the transcription once when both actions are requested together' do
    request('transcription')
    request('review')

    perform_enqueued_jobs(only: described_class)

    expect(audio_api).to have_received(:transcribe).once
    expect(attachment.reload.meta).to include('transcribed_text' => 'Ten bags please.', 'audio_review' => review)
    expect(consumed).to eq(5)
  end

  it 'gives the transcript for free when the review was requested first' do
    request('review')
    request('transcription')

    perform_enqueued_jobs(only: described_class)

    expect(audio_api).to have_received(:transcribe).once
    expect(consumed).to eq(5)
    expect(work).to eq({})
  end

  it 'waits without calling the provider while another process works on the same audio' do
    id = request('transcription')[:request_id]
    another_session do |connection|
      connection.exec_params('SELECT pg_advisory_lock(hashtextextended($1, 0))', ["audio/#{attachment.id}"])
      expect { described_class.perform_now(attachment.id, 'transcription', id, 'en') }.to have_enqueued_job(described_class)
      expect(audio_api).not_to have_received(:transcribe)
      expect(work.dig('transcription', 'status')).to eq('processing')
    end

    described_class.perform_now(attachment.id, 'transcription', id, 'en')
    expect(audio_api).to have_received(:transcribe).once
  end

  it 'reports a failure to the agent without charging and allows one charged retry' do
    allow(audio_api).to receive(:transcribe).and_raise(Faraday::TimeoutError)
    failed = request('transcription')
    perform_enqueued_jobs(only: described_class)
    expect(work).to eq('transcription' => { 'id' => failed[:request_id], 'status' => 'failed' })
    expect(consumed).to eq(0)

    allow(audio_api).to receive(:transcribe).and_return({ 'text' => 'Ten bags please.' })
    expect(request('transcription')[:request_id]).not_to eq(failed[:request_id])
    perform_enqueued_jobs(only: described_class)
    expect(consumed).to eq(5)
  end

  it 'returns the credits of a killed process before a later retry charges again' do
    request('transcription')
    clear_enqueued_jobs
    account.reserve_captain_ai_usage!(bucket: :internal, reservation_id: 'killed', units: 5)
    attachment.reload.update!(meta: attachment.meta.merge('audio_reservation_id' => 'killed'))
    expect(consumed).to eq(5)

    travel 16.minutes do
      expect(work).to eq({})
      request('transcription')
      perform_enqueued_jobs(only: described_class)
    end
    expect(consumed).to eq(5)
    expect(attachment.reload.meta['transcribed_text']).to be_present
  end

  it 'refuses without queuing when the quota cannot cover the audio' do
    account.current_usage_period.update!(internal_calls_consumed: 18)

    expect(request('transcription')).to include(error: 'quota_insufficient', quota: { units: 5, remaining: 2, reason: 'quota_insufficient' })
    expect(enqueued_jobs.select { |job| job['job_class'] == described_class.name }).to be_empty
    expect(work).to eq({})
  end

  [15, 18, 20].each do |reserved_total|
    it "recovers an orphan before preflight with #{20 - reserved_total} units remaining" do
      request('review')
      clear_enqueued_jobs
      account.current_usage_period.update!(internal_calls_consumed: reserved_total - 5)
      account.reserve_captain_ai_usage!(bucket: :internal, reservation_id: 'orphan', units: 5)
      attachment.reload.update!(meta: attachment.meta.merge('audio_reservation_id' => 'orphan'))

      travel 16.minutes do
        result = request('review')
        expect(result).to include(status: 'processing')
        expect(consumed).to eq(reserved_total - 5)
        perform_enqueued_jobs(only: described_class)
      end
      expect(consumed).to eq(reserved_total)
      expect(attachment.reload.meta['audio_review']).to eq(review)
    end
  end

  it 'refunds an expired orphan without another request and never refunds twice' do
    account.current_usage_period.update!(internal_calls_consumed: 5)
    account.reserve_captain_ai_usage!(bucket: :internal, reservation_id: 'orphan', units: 3)
    attachment.update!(meta: attachment.meta.merge('audio_reservation_id' => 'orphan'))

    travel 16.minutes do
      Messages::AudioReservationRecoveryJob.perform_now
      expect(consumed).to eq(5)
      Messages::AudioReservationRecoveryJob.perform_now
      expect(account.release_captain_ai_usage!(bucket: :internal, reservation_id: 'orphan')).to be(false)
      expect(consumed).to eq(5)
    end
  end

  it 'keeps a live reservation even after expiry while another session owns the audio lock' do
    account.reserve_captain_ai_usage!(bucket: :internal, reservation_id: 'live', units: 3)
    attachment.update!(meta: attachment.meta.merge('audio_reservation_id' => 'live'))

    another_session do |connection|
      connection.exec_params('SELECT pg_advisory_lock(hashtextextended($1, 0))', ["audio/#{attachment.id}"])
      travel 16.minutes do
        Messages::AudioReservationRecoveryJob.perform_now
        expect(request('review')).to include(status: 'processing')
        expect(consumed).to eq(3)
        expect(AiUsageReservation.find_by!(reservation_id: 'live').released_at).to be_nil
      end
    end
  end

  describe 'automatic transcription' do
    before do
      account.update!(audio_transcription_mode: 'automatic')
      attachment.update!(meta: { duration_seconds: 45 })
    end

    def automatic_request
      Messages::AudioRequestService.new(Attachment.find(attachment.id), 'transcription').enqueue(automatic: true)
    end

    it 'transcribes and charges once when two people open the conversation at the same time' do
      first = automatic_request
      expect(automatic_request).to eq(first)
      expect(work['transcription']).to include('automatic' => true, 'status' => 'processing')

      perform_enqueued_jobs(only: described_class)

      expect(audio_api).to have_received(:transcribe).once
      expect(consumed).to eq(2)
      expect(automatic_request).to include(success: true, transcriptions: 'Ten bags please.')
      expect(consumed).to eq(2)
    end

    it 'charges once when one person opens the chat while another presses the button' do
      automatic_request
      request('review')

      perform_enqueued_jobs(only: described_class)

      expect(audio_api).to have_received(:transcribe).once
      expect(attachment.reload.meta['audio_review']).to eq(review)
      expect(consumed).to eq(2)
    end

    it 'does not try again on its own after a failure, but a person can' do
      allow(audio_api).to receive(:transcribe).and_raise(Faraday::TimeoutError)
      automatic_request
      perform_enqueued_jobs(only: described_class)

      expect(automatic_request).to eq(error: 'automatic_not_allowed')
      expect(request('transcription')).to include(status: 'processing')
      expect(consumed).to eq(0)
    end
  end
end
