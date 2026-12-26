require 'rails_helper'

RSpec.describe 'Conversation hover preview', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, agent_last_seen_at: 1.hour.ago) }
  let(:path) { preview_api_v1_account_conversation_messages_url(account_id: account.id, conversation_id: conversation.display_id) }

  it 'returns the last three unread customer messages without changing read state or the unread count' do
    create(:inbox_member, inbox: inbox, user: agent)
    create(:message, conversation: conversation, message_type: :incoming, created_at: 2.hours.ago)
    incoming = Array.new(4) do |index|
      create(:message, conversation: conversation, message_type: :incoming, content: "Customer #{index}", created_at: 10.minutes.ago + index.seconds)
    end
    create(:message, conversation: conversation, message_type: :outgoing)
    create(:message, conversation: conversation, message_type: :activity)
    create(:message, conversation: conversation, message_type: :incoming, private: true)
    seen = conversation.reload.agent_last_seen_at
    unread = conversation.unread_incoming_messages.size

    2.times do
      get path, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq(incoming.last(3).map(&:id))
      expect(conversation.reload.agent_last_seen_at).to eq(seen)
      expect(conversation.unread_incoming_messages.size).to eq(unread)
    end
  end

  it 'returns no messages when the customer messages are already read' do
    create(:inbox_member, inbox: inbox, user: agent)
    create(:message, conversation: conversation, message_type: :incoming, created_at: 2.hours.ago)

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'denies an agent without access to the inbox' do
    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires authentication' do
    get path, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
