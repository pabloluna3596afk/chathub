require 'rails_helper'

RSpec.describe 'Enterprise contact permission consumers', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'inbox' }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:company) { create(:company, account: account) }
  let!(:visible) { create(:contact, account: account, company: company, assigned_agent: agent, email: 'visible@local.test') }
  let!(:hidden) { create(:contact, account: account, company: company, email: 'hidden@local.test') }

  before { account.enable_features!('companies') }

  it 'uses visible contacts for the company count, list and sort' do
    get "/api/v1/accounts/#{account.id}/companies", headers: headers, params: { sort: '-contacts_count' }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].first['contacts_count']).to eq(1)
    get "/api/v1/accounts/#{account.id}/companies/#{company.id}/contacts", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].pluck('id')).to eq([visible.id])
    expect(response.body).not_to include(hidden.email)
  end

  it 'does not list company notes from a hidden contact' do
    create(:note, account: account, contact: hidden, user: agent, content: 'Confidential note')
    get "/api/v1/accounts/#{account.id}/companies/#{company.id}/notes", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('Confidential note')
  end

  it 'denies direct contact requests for a custom role without contact access' do
    role = create(:custom_role, account: account, permissions: ['conversation_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    get "/api/v1/accounts/#{account.id}/contacts/#{visible.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
