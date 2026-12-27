require 'rails_helper'

RSpec.describe 'Conversation closing requirements', type: :request do
  let(:account) { create(:account, settings: { conversation_required_attributes: ['total'] }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/closure_requirements" }

  before { create(:inbox_member, user: agent, inbox: conversation.inbox) }

  it 'returns missing data without changing the conversation' do
    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('allowed' => false)
    expect(response.parsed_body['errors']).to include(hash_including('attribute_key' => 'total', 'code' => 'required_on_resolve'))
    expect(conversation.reload).to be_open
  end

  it 'allows closing once the required value is saved' do
    conversation.update!(custom_attributes: { total: 40 })
    get path, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body).to eq('allowed' => true, 'errors' => [])
  end

  it 'does not disclose requirements to an unauthenticated caller' do
    get path, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not disclose another account conversation' do
    other_agent = create(:user, account: create(:account), role: :administrator)
    get path, headers: other_agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns a 422 with the same missing field when closing through the API' do
    post "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/toggle_status",
         params: { status: 'resolved' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['errors']['status']).to include(hash_including('attribute_key' => 'total', 'code' => 'required_on_resolve'))
    expect(conversation.reload).to be_open
  end

  it 'does not block the contact when mute cannot resolve the conversation' do
    post "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/mute",
         headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(conversation.reload).to be_open
    expect(conversation.contact).not_to be_blocked
  end
end
