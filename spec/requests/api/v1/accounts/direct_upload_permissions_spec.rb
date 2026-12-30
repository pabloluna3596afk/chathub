require 'rails_helper'

RSpec.describe 'Conversation direct upload permissions', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/direct_uploads" }
  let(:blob_params) do
    { blob: { filename: 'avatar.png', byte_size: 1234, checksum: 'dsjbsdhbfif3874823mnsdbf', content_type: 'image/png' } }
  end

  it 'requires access to the conversation inbox for a session' do
    expect do
      post path, headers: agent.create_new_auth_token, params: blob_params, as: :json
    end.not_to change(ActiveStorage::Blob, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires access to the conversation inbox for an API token' do
    expect do
      post path, headers: { api_access_token: agent.access_token.token }, params: blob_params, as: :json
    end.not_to change(ActiveStorage::Blob, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  it 'honors a restricted custom role even when the user belongs to the inbox' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)

    expect do
      post path, headers: agent.create_new_auth_token, params: blob_params, as: :json
    end.not_to change(ActiveStorage::Blob, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  it 'accepts an agent with access to the conversation' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    post path, headers: agent.create_new_auth_token, params: blob_params, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'accepts an administrator without an inbox membership' do
    admin = create(:user, account: account, role: :administrator)
    post path, headers: admin.create_new_auth_token, params: blob_params, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'returns not found for a conversation outside the account' do
    post "/api/v1/accounts/#{account.id}/conversations/2147483647/direct_uploads",
         headers: agent.create_new_auth_token, params: blob_params, as: :json

    expect(response).to have_http_status(:not_found)
  end
end
