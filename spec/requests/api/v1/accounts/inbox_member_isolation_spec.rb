require 'rails_helper'

RSpec.describe 'Inbox member account isolation', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account) }
  let(:other_agent) { create(:user, account: other_account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:path) { "/api/v1/accounts/#{account.id}/inbox_members" }

  [:post, :patch].each do |verb|
    it "rejects a foreign member in #{verb} without changing existing members" do
      create(:inbox_member, inbox: inbox, user: agent)
      public_send(verb, path, headers: admin.create_new_auth_token,
                              params: { inbox_id: inbox.id, user_ids: [other_agent.id] }, as: :json)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(inbox.reload.members).to contain_exactly(agent)
    end
  end

  [nil, 1, ['1'], [nil]].product([:post, :patch, :delete]).each do |user_ids, verb|
    it "rejects malformed #{user_ids.inspect} member IDs in #{verb}" do
      create(:inbox_member, inbox: inbox, user: agent)
      public_send(verb, path, headers: admin.create_new_auth_token,
                              params: { inbox_id: inbox.id, user_ids: user_ids }, as: :json)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(inbox.reload.members).to contain_exactly(agent)
    end
  end

  it 'accepts a member who belongs to the account' do
    post path, headers: admin.create_new_auth_token, params: { inbox_id: inbox.id, user_ids: [agent.id] }, as: :json

    expect(response).to have_http_status(:success)
    expect(inbox.members).to contain_exactly(agent)
  end

  it 'does not allow an agent to add members' do
    post path, headers: agent.create_new_auth_token, params: { inbox_id: inbox.id, user_ids: [other_agent.id] }, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(inbox.members).to be_empty
  end
end
