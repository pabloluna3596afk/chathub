require 'rails_helper'

RSpec.describe Messages::InReplyToMessageBuilder do
  let(:conversation) { create(:conversation) }
  let(:other_conversation) { create(:conversation, account: conversation.account, inbox: conversation.inbox) }
  let!(:quoted_message) { create(:message, conversation: other_conversation, source_id: 'external-quote') }

  %i[incoming outgoing].each do |message_type|
    context "with an #{message_type} message" do
      let(:message) { build(:message, conversation: conversation, message_type: message_type) }

      it 'does not link a local id from another conversation' do
        described_class.new(message: message, in_reply_to: quoted_message.id, in_reply_to_external_id: quoted_message.source_id).perform

        expect(message.content_attributes[:in_reply_to]).to be_nil
        expect(message.content_attributes[:in_reply_to_external_id]).to eq(message_type == :incoming ? 'external-quote' : nil)
      end

      it 'does not look up an external id outside the current conversation' do
        described_class.new(message: message, in_reply_to: nil, in_reply_to_external_id: quoted_message.source_id).perform

        expect(message.content_attributes[:in_reply_to]).to be_nil
        expect(message.content_attributes[:in_reply_to_external_id]).to eq(message_type == :incoming ? 'external-quote' : nil)
      end

      it 'keeps valid context inside the current conversation' do
        local_message = create(:message, conversation: conversation, source_id: 'local-quote')
        described_class.new(message: message, in_reply_to: local_message.id, in_reply_to_external_id: nil).perform

        expect(message.content_attributes).to include('in_reply_to' => local_message.id, 'in_reply_to_external_id' => 'local-quote')
      end

      it 'leaves absent reply context absent' do
        described_class.new(message: message, in_reply_to: nil, in_reply_to_external_id: nil).perform

        expect(message.content_attributes[:in_reply_to]).to be_nil
        expect(message.content_attributes[:in_reply_to_external_id]).to be_nil
      end
    end
  end
end
