require 'rails_helper'

RSpec.describe Twilio::SendOnTwilioService do
  let(:channel) { create(:channel_twilio_sms, :whatsapp) }
  let(:conversation) { create(:conversation, account: channel.account, inbox: channel.inbox) }
  let(:blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
  let(:messages) { conversation.messages.outgoing.order(:id).to_a }
  let(:client) { instance_double(Twilio::REST::Client) }
  let(:deliveries) { instance_double(Twilio::REST::Api::V2010::AccountContext::MessageList) }
  let(:bodies) { [] }

  before do
    allow(Twilio::REST::Client).to receive(:new).and_return(client)
    allow(client).to receive(:messages).and_return(deliveries)
    create(:message, conversation: conversation, account: channel.account, message_type: :incoming)
    Messages::MessageBuilder.new(nil, conversation, content: 'Caption', attachments: [blob, blob]).perform
    clear_enqueued_jobs
  end

  it 'waits for the first file even when the second job starts first' do
    allow(deliveries).to receive(:create) do |**params|
      bodies << params
      instance_double(Twilio::REST::Api::V2010::AccountContext::MessageInstance, sid: "file-#{bodies.size}")
    end

    SendReplyJob.perform_now(messages.last.id)
    expect(deliveries).not_to have_received(:create)
    expect(SendReplyJob).to have_been_enqueued.with(messages.last.id)
    SendReplyJob.perform_now(messages.first.id)
    2.times { SendReplyJob.perform_now(messages.last.id) }

    expect(bodies.map { |body| body[:body] }).to eq(['Caption', nil])
    expect(bodies.map { |body| body[:media_url].size }).to eq([1, 1])
    expect(messages.map { |message| message.reload.source_id }).to eq(%w[file-1 file-2])
  end

  it 'retries just the failed file through the message API', type: :request do
    allow(deliveries).to receive(:create) do |**params|
      bodies << params
      raise Twilio::REST::TwilioError, 'Upload refused' if bodies.size == 2

      instance_double(Twilio::REST::Api::V2010::AccountContext::MessageInstance, sid: "file-#{bodies.size}")
    end

    messages.each { |message| SendReplyJob.perform_now(message.id) }
    expect(messages.first.reload.source_id).to eq('file-1')
    expect(messages.last.reload).to be_failed
    user = create(:user, account: channel.account, role: :administrator)
    post "/api/v1/accounts/#{channel.account_id}/conversations/#{conversation.display_id}/messages/#{messages.last.id}/retry",
         headers: user.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    SendReplyJob.perform_now(messages.last.id)
    SendReplyJob.perform_now(messages.first.id)

    expect(deliveries).to have_received(:create).exactly(3).times
    expect(messages.first.reload.source_id).to eq('file-1')
    expect(messages.last.reload.source_id).to eq('file-3')
  end
end
