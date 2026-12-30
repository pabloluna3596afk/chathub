require 'rails_helper'

RSpec.describe Whatsapp::SendOnWhatsappService do
  shared_examples 'ordered file deliveries' do
    let(:channel) { create(:channel_whatsapp, provider: provider, sync_templates: false, validate_provider_config: false) }
    let(:conversation) { create(:conversation, account: channel.account, inbox: channel.inbox) }
    let(:blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
    let(:messages) { conversation.messages.outgoing.order(:id).to_a }
    let(:bodies) { [] }
    let(:endpoint) do
      provider == 'default' ? 'https://waba.360dialog.io/v1/messages' : "https://graph.facebook.com/v24.0/#{channel.provider_config['phone_number_id']}/messages"
    end

    before do
      stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
      if provider == 'whatsapp_cloud'
        stub_request(:post, "https://graph.facebook.com/v22.0/#{channel.provider_config['phone_number_id']}/media")
          .to_return(status: 200, body: { id: 'local-media' }.to_json, headers: { 'content-type' => 'application/json' })
      end
      create(:message, conversation: conversation, account: channel.account, message_type: :incoming)
      Messages::MessageBuilder.new(nil, conversation, content: 'Caption', attachments: [blob, blob]).perform
      clear_enqueued_jobs
    end

    it 'waits when the second job runs first and sends each file once in order' do
      request = stub_request(:post, endpoint).to_return do |call|
        bodies << JSON.parse(call.body)
        { status: 200, body: { messages: [{ id: "file-#{bodies.size}" }] }.to_json, headers: { 'content-type' => 'application/json' } }
      end

      SendReplyJob.perform_now(messages.last.id)
      expect(request).not_to have_been_requested
      expect(SendReplyJob).to have_been_enqueued.with(messages.last.id)
      SendReplyJob.perform_now(messages.first.id)
      2.times { SendReplyJob.perform_now(messages.last.id) }

      expect(request).to have_been_requested.twice
      expect(bodies.map { |body| body.dig('image', 'caption') }).to eq(['Caption', nil])
      expect(messages.map { |message| message.reload.source_id }).to eq(%w[file-1 file-2])
    end

    it 'keeps failure and manual retry local to the failed file', type: :request do
      request = stub_request(:post, endpoint).to_return(
        { status: 200, body: { messages: [{ id: 'file-1' }] }.to_json, headers: { 'content-type' => 'application/json' } },
        { status: 400, body: { meta: { developer_message: 'Upload refused' }, error: { message: 'Upload refused' } }.to_json,
          headers: { 'content-type' => 'application/json' } },
        { status: 200, body: { messages: [{ id: 'file-2' }] }.to_json, headers: { 'content-type' => 'application/json' } }
      )

      messages.each { |message| SendReplyJob.perform_now(message.id) }
      expect(messages.first.reload.source_id).to eq('file-1')
      expect(messages.last.reload).to be_failed
      user = create(:user, account: channel.account, role: :administrator)
      post "/api/v1/accounts/#{channel.account_id}/conversations/#{conversation.display_id}/messages/#{messages.last.id}/retry",
           headers: user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      SendReplyJob.perform_now(messages.last.id)
      SendReplyJob.perform_now(messages.first.id)

      expect(request).to have_been_requested.times(3)
      expect(messages.first.reload.source_id).to eq('file-1')
      expect(messages.last.reload.source_id).to eq('file-2')
    end

    it 'continues with later files after the earlier one has a terminal failure' do
      messages.first.update!(status: :failed)
      request = stub_request(:post, endpoint)
                .to_return(status: 200, body: { messages: [{ id: 'file-2' }] }.to_json, headers: { 'content-type' => 'application/json' })

      SendReplyJob.perform_now(messages.last.id)

      expect(request).to have_been_requested.once
      expect(messages.first.reload).to be_failed
      expect(messages.last.reload.source_id).to eq('file-2')
    end
  end

  %w[default whatsapp_cloud].each do |provider_name|
    context "with #{provider_name}" do
      let(:provider) { provider_name }

      it_behaves_like 'ordered file deliveries'
    end
  end
end
