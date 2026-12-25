require 'rails_helper'

RSpec.describe Messages::AutomaticAudioRule do
  let(:account) { create(:account, audio_transcription_mode: 'automatic') }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:message) { create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming) }
  let(:attachment) do
    message.attachments.create!(account: account, file_type: :audio, meta: { duration_seconds: 60 },
                                file: { io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'voice.mp3', content_type: 'audio/mpeg' })
  end

  before do
    account.enable_features!('captain_integration', 'captain_tasks')
    put_account_on_plan(account, captain_internal_calls: 100)
  end

  def allowed?
    described_class.new(Attachment.find(attachment.id)).allowed?
  end

  it 'accepts a recent short audio from a customer and tells the dashboard' do
    expect(allowed?).to be(true)
    expect(attachment.dashboard_data).to include(audio_automatic: true, duration: 60.0)
    expect(attachment.push_event_data).not_to include(:audio_automatic)
  end

  %w[off button].each do |mode|
    it "never runs with the account on #{mode}" do
      account.update!(audio_transcription_mode: mode)
      expect(allowed?).to be(false)
    end
  end

  it 'rejects long audios and those whose duration nobody knows' do
    attachment.update!(meta: { duration_seconds: 61 })
    expect(allowed?).to be(false)
    attachment.update!(meta: {})
    expect(allowed?).to be(false)
  end

  it 'rejects audios older than a day' do
    message.update!(created_at: 25.hours.ago)
    expect(allowed?).to be(false)
  end

  it 'rejects resolved conversations' do
    attachment
    conversation.reload.update!(status: :resolved)
    expect(allowed?).to be(false)
  end

  it 'rejects audios sent by the team, private notes and deleted messages' do
    message.update!(message_type: :outgoing)
    expect(allowed?).to be(false)
    message.update!(message_type: :incoming, private: true)
    expect(allowed?).to be(false)
    message.update!(private: false, content_attributes: { deleted: true })
    expect(allowed?).to be(false)
  end

  it 'leaves the conversations Captain attends to Captain' do
    conversation.update!(status: :pending, ai_assignee: create(:captain_assistant, account: account), assignee: nil)
    expect(allowed?).to be(false)
  end

  it 'stops when ten percent of the internal actions remain, while the button still works' do
    account.current_usage_period.update!(internal_calls_consumed: 89)
    expect(allowed?).to be(true)
    account.current_usage_period.update!(internal_calls_consumed: 90)
    expect(allowed?).to be(false)
    expect(Attachment.find(attachment.id).dashboard_data[:audio_review_quota]).to include(available: true, units: 2)
  end

  it 'does not repeat an audio already transcribed, silent or failed' do
    [{ transcribed_text: 'Hi' }, { audio_empty_attempts: 1 }, { audio_work: { transcription: { status: 'failed' } } }].each do |meta|
      attachment.update!(meta: meta.merge(duration_seconds: 10))
      expect(allowed?).to be(false)
    end
  end

  it 'respects the plan' do
    account.disable_features!('captain_tasks')
    expect(allowed?).to be(false)
  end
end
