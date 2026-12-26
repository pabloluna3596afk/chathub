require 'rails_helper'

RSpec.describe Attachment do
  let(:account) { create(:account, audio_transcriptions: true) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:blob) do
    ActiveStorage::Blob.create_and_upload!(io: File.open(Rails.root.join('spec/assets/sample.mp3')),
                                           filename: 'voice.mp3', content_type: 'audio/mpeg')
  end
  let!(:recordings) do
    account.enable_features!('captain_integration', 'captain_tasks')
    put_account_on_plan(account, captain_internal_calls: 20)
    Array.new(20) do
      message = create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming)
      message.attachments.create!(account: account, file_type: :audio, meta: { duration_seconds: 61 }, file: blob)
    end
  end

  it 'computes account availability once per request and keeps quota queries bounded for twenty audios' do
    audios = described_class.includes(:account, message: [:account, :conversation], file_attachment: :blob).where(id: recordings.map(&:id)).to_a
    allow(Messages::AudioQuotaPreview).to receive(:availability_for).and_call_original
    counts = [1, 20].map do |size|
      Rails.application.executor.wrap do
        queries = []
        subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*_event, payload|
          queries << payload[:sql] unless payload[:cached] || payload[:name].to_s.match?(/SCHEMA|TRANSACTION/)
        end
        payloads = audios.first(size).map(&:dashboard_data)
        expect(payloads.first.dig(:audio_review_quota, :units)).to eq(3)
        expect(payloads).to all(include(transcription_quota: hash_including(units: 3), audio_review_quota: hash_including(units: 3)))
        queries.length
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end
    end
    expect(Messages::AudioQuotaPreview).to have_received(:availability_for).twice
    expect(counts.last).to be <= counts.first
    RSpec.configuration.reporter.message("AUDIO_QUOTA_QUERIES one=#{counts.first} twenty=#{counts.last}")
  end

  it 'tells agents when the internal bag cannot pay for the audio, without exposing the balance elsewhere' do
    audio = recordings.first
    account.current_usage_period.update!(internal_calls_consumed: 19)
    data = Rails.application.executor.wrap { audio.dashboard_data }
    expect(data[:audio_review_quota]).to include(available: false, reason: 'quota_insufficient', units: 3, remaining: 1)
    expect(data[:transcription_quota]).to include(available: false, reason: 'quota_insufficient', units: 3, remaining: 1)
    expect(audio.push_event_data[:transcription_quota]).not_to include(:remaining)

    account.current_usage_period.update!(internal_calls_consumed: 20)
    data = Rails.application.executor.wrap { audio.message.reload.attachments.first.dashboard_data }
    expect(data[:audio_review_quota]).to include(available: false, reason: 'quota_exhausted')
  end

  it 'does not reuse request availability across independent requests' do
    audio = recordings.first
    Rails.application.executor.wrap { expect(audio.dashboard_data[:audio_review_quota][:available]).to be(true) }
    account.update!(audio_transcriptions: false)
    audio.message.reload
    Rails.application.executor.wrap { expect(audio.dashboard_data[:audio_review_quota][:available]).to be(false) }
  end
end
