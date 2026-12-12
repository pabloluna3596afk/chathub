require 'rails_helper'

RSpec.describe 'Reported conversation bulk actions', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:payload) { { type: 'Conversation', report_results: true, ids: [conversation.display_id], fields: { status: 'resolved' } } }
  let(:url) { "/api/v1/accounts/#{account.id}/bulk_actions" }

  it 'returns the actual result without enqueueing the bulk job' do
    expect do
      post url, headers: admin.create_new_auth_token, params: payload, as: :json
    end.not_to have_enqueued_job(BulkActionsJob)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['results']).to eq([{ 'id' => conversation.display_id, 'status' => 'updated' }])
    expect(conversation.reload).to be_resolved
  end

  it 'requires membership in the requested account' do
    outsider = create(:user)
    post url, headers: outsider.create_new_auth_token, params: payload, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(conversation.reload).to be_open
  end

  [[], ['1'], [0], Array.new(201, 1)].each do |ids|
    it "rejects invalid or oversized IDs #{ids.first.inspect}, length #{ids.length}" do
      post url, headers: admin.create_new_auth_token, params: payload.merge(ids: ids), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.reload).to be_open
    end
  end

  it 'rejects an unknown state at the boundary' do
    post url, headers: admin.create_new_auth_token, params: payload.merge(fields: { status: 'missing' }), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects malformed fields at the boundary' do
    post url, headers: admin.create_new_auth_token, params: payload.merge(fields: 'resolved'), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'reports inaccessible conversations individually' do
    agent = create(:user, account: account, role: :agent)
    post url, headers: agent.create_new_auth_token, params: payload, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['results']).to eq([{ 'id' => conversation.display_id, 'status' => 'unavailable' }])
    expect(conversation.reload).to be_open
  end
end
