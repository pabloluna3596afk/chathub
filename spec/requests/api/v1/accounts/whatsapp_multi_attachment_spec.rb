require 'rails_helper'

RSpec.describe 'WhatsApp messages with multiple attachments', type: :request do
  shared_examples 'single-file WhatsApp messages' do
    let(:account) { channel.account }
    let(:user) { create(:user, account: account, role: :administrator) }
    let(:conversation) { create(:conversation, inbox: channel.inbox, account: account) }
    let!(:first_blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
    let(:second_blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
    let(:blobs) { [second_blob, first_blob] }
    let(:messages) { conversation.messages.outgoing.order(:id).to_a }
    let(:url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages" }

    before do
      stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
      create(:message, conversation: conversation, account: account, message_type: :incoming)
    end

    after { Current.reset }

    it 'splits API uploads in order with the caption only on the first and returns the first message' do
      post url, headers: user.create_new_auth_token,
                params: { content: 'Files', private: false, attachments: blobs.map(&:signed_id) }, as: :json

      expect(response).to have_http_status(:ok)
      expect(messages.size).to eq(2)
      expect(messages.map(&:content)).to eq(['Files', nil])
      expect(messages.map { |message| message.attachments.sole.file.blob_id }).to eq(blobs.map(&:id))
      expect(response.parsed_body['id']).to eq(messages.first.id)
      expect(messages.map(&:sender)).to eq([user, user])
    end

    it 'splits the content and files selected from a saved quick response' do
      canned = create(:canned_response, account: account, content: 'Saved reply')
      canned.files.attach(blobs)

      post url, headers: user.create_new_auth_token,
                params: { content: canned.content, private: false, attachments: canned.files.blobs.map(&:signed_id) }, as: :json

      expect(response).to have_http_status(:ok)
      expect(messages.map(&:content)).to eq(['Saved reply', nil])
      expect(messages.map { |message| message.attachments.sole.file.blob_id }).to eq(canned.files.blobs.map(&:id))
    end

    it 'splits macro attachments in the saved action order and preserves their source' do
      macro = create(:macro, account: account, created_by: user)
      macro.files.attach(blobs)
      macro.update!(actions: [{ action_name: 'send_attachment', action_params: blobs.map(&:id) }])

      Macros::ExecutionService.new(macro, conversation, user).perform

      expect(messages.size).to eq(2)
      expect(messages.map { |message| message.attachments.sole.file.blob_id }).to eq(blobs.map(&:id))
      expect(messages.map { |message| message.content_attributes.dig('message_source', 'id') }).to eq([macro.id, macro.id])
    end

    it 'splits automation attachments in the saved action order and preserves their source' do
      rule = create(:automation_rule, account: account)
      rule.files.attach(blobs)
      rule.update!(actions: [{ action_name: 'send_attachment', action_params: blobs.map(&:id) }])

      AutomationRules::ActionService.new(rule, account, conversation).perform

      expect(messages.size).to eq(2)
      expect(messages.map { |message| message.attachments.sole.file.blob_id }).to eq(blobs.map(&:id))
      expect(messages.map { |message| message.content_attributes['automation_rule_id'] }).to eq([rule.id, rule.id])
    end

    it 'splits scheduled attachments atomically and does not recreate them when the job is repeated' do
      payload = Messages::DeferredOutboundJob.new(conversation_id: conversation.id, content: 'Scheduled',
                                                  blob_ids: blobs.map(&:id), user_id: user.id).serialize

      2.times { Messages::DeferredOutboundJob.execute(payload) }

      expect(messages.size).to eq(2)
      expect(messages.map(&:content)).to eq(['Scheduled', nil])
      expect(messages.map { |message| message.attachments.sole.file.blob_id }).to eq(blobs.map(&:id))
      expect(messages.map { |message| message.additional_attributes['deferred_outbound_job_id'] }.uniq.size).to eq(1)
      expect(messages.map(&:sender)).to eq([user, user])
    end

    it 'keeps the existing single-file composer payload as one message' do
      post url, headers: user.create_new_auth_token,
                params: { content: 'Caption', private: false, attachments: [first_blob.signed_id] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(messages.sole.attachments.sole.file.blob).to eq(first_blob)
    end

    it 'keeps private notes together' do
      message = Messages::MessageBuilder.new(user, conversation, content: 'Note', private: true, attachments: blobs).perform

      expect(messages).to eq([message])
      expect(message).to be_private
      expect(message.attachments.size).to eq(2)
    end

    %i[inbox channel_email channel_twilio_sms].each do |factory|
      it "keeps #{factory} attachments together" do
        inbox = factory == :inbox ? create(:inbox, account: account) : create(factory, account: account).inbox
        other_conversation = create(:conversation, inbox: inbox, account: account)

        message = Messages::MessageBuilder.new(user, other_conversation, content: 'Files', attachments: blobs).perform

        expect(other_conversation.messages.outgoing.to_a).to eq([message])
        expect(message.attachments.size).to eq(2)
      end
    end

    it 'rolls the entire batch back if a later upload is invalid' do
      expect do
        Messages::MessageBuilder.new(user, conversation, content: 'Files', attachments: [first_blob.signed_id, 'invalid']).perform
      end.to raise_error(ActiveSupport::MessageVerifier::InvalidSignature)

      expect(messages).to be_empty
    end
  end

  %w[default whatsapp_cloud twilio].each do |provider|
    context "with #{provider}" do
      let(:channel) do
        if provider == 'twilio'
          create(:channel_twilio_sms, :whatsapp)
        else
          create(:channel_whatsapp, provider: provider, sync_templates: false, validate_provider_config: false)
        end
      end

      it_behaves_like 'single-file WhatsApp messages'
    end
  end
end
