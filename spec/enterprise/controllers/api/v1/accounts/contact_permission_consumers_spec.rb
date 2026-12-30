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

  %w[conversations attachments calendar_events].each do |endpoint|
    it "keeps #{endpoint} in an authorized chat available to a role without the directory" do
      role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
      account.account_users.find_by!(user: agent).update!(custom_role: role)
      inbox = create(:inbox, account: account)
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: visible, assignee: agent)
      get "/api/v1/accounts/#{account.id}/contacts/#{visible.id}/#{endpoint}", headers: headers
      expect(response).to have_http_status(:ok)
      get "/api/v1/accounts/#{account.id}/contacts/#{hidden.id}/#{endpoint}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'hides direct channel lookups from a role without contact access' do
    role = create(:custom_role, account: account, permissions: ['conversation_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    inbox = create(:inbox, account: account)
    create(:inbox_member, inbox: inbox, user: agent)
    identity = create(:contact_inbox, inbox: inbox, contact: visible)
    post "/api/v1/accounts/#{account.id}/contact_inboxes/filter", headers: headers,
                                                                  params: { inbox_id: inbox.id, source_id: identity.source_id }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include(visible.email)
    role.update!(permissions: %w[conversation_manage contact_view_inbox])
    post "/api/v1/accounts/#{account.id}/contact_inboxes/filter", headers: headers,
                                                                  params: { inbox_id: inbox.id, source_id: identity.source_id }, as: :json
    expect(response).to have_http_status(:ok)
  end

  it 'keeps variables inside an authorized chat available without granting contact-directory access' do
    role = create(:custom_role, account: account, permissions: ['conversation_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    inbox = create(:inbox, account: account)
    create(:inbox_member, inbox: inbox, user: agent)
    conversation = create(:conversation, account: account, inbox: inbox, contact: visible)
    url = "/api/v1/accounts/#{account.id}/variables/preview"
    post url, headers: headers, params: { texts: ['{{contact.email}}'], contexts: [{ contact_id: visible.id }] }, as: :json
    expect(response).to have_http_status(:not_found)
    post url, headers: headers,
              params: { texts: ['{{contact.email}}'], contexts: [{ contact_id: visible.id, conversation_id: conversation.display_id }] }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(visible.email)
  end

  it 'does not disclose contacts through survey reports to a report-only role' do
    role = create(:custom_role, account: account, permissions: ['report_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    survey = create(:csat_survey_response, account: account, contact: hidden)
    get "/api/v1/accounts/#{account.id}/csat_survey_responses", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(hidden.email)
    expect(response.parsed_body).to be_empty
    patch "/api/v1/accounts/#{account.id}/csat_survey_responses/#{survey.id}", headers: headers,
                                                                               params: { csat_review_notes: 'Changed' }, as: :json
    expect(response).to have_http_status(:not_found)
    account.enable_features!('customer_data_export')
    time_range = { since: 1.day.ago.to_i.to_s, until: 1.day.from_now.to_i.to_s }
    get "/api/v1/accounts/#{account.id}/csat_survey_responses/download", headers: headers,
                                                                         params: time_range
    expect(response).to have_http_status(:unauthorized)
  end

  it 'downloads survey customer fields only for visible contacts with export permission' do
    role = create(:custom_role, account: account, permissions: %w[report_manage contact_view_inbox contact_export])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    account.enable_features!('customer_data_export')
    create(:csat_survey_response, account: account, contact: hidden)
    create(:csat_survey_response, account: account, contact: visible)
    time_range = { since: 1.day.ago.to_i.to_s, until: 1.day.from_now.to_i.to_s }
    get "/api/v1/accounts/#{account.id}/csat_survey_responses/download", headers: headers, params: time_range
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(visible.email)
    expect(response.body).not_to include(hidden.email)
  end
end
