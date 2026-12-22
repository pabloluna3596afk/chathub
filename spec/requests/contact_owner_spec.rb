require 'rails_helper'

RSpec.describe 'Contact owner boundaries', type: :request do
  let(:plan) { Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: %w[contact_owner api_and_webhooks customer_data_export]) }
  let(:account) { create(:account, plan: plan) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account) }
  let(:headers) { admin.create_new_auth_token }
  let(:account_url) { "/api/v1/accounts/#{account.id}" }
  let(:contact_url) { "#{account_url}/contacts/#{contact.id}" }

  it 'returns effective availability and preserves the settings shape' do
    get account_url, headers: headers
    expect(response.parsed_body).to include('contact_owner_available' => true, 'contact_owner_enabled' => true,
                                            'settings' => account.reload.settings_for_api)
    account.update!(settings: { contact_owner_enabled: false })
    get account_url, headers: headers
    expect(response.parsed_body['contact_owner_available']).to be(true)
    expect(response.parsed_body['contact_owner_enabled']).to be(false)
  end

  it 'allows admins to save all settings at their boundary values' do
    patch account_url, headers: headers,
                       params: { contact_owner_enabled: false, contact_owner_auto_set: false,
                                 contact_owner_offline_policy: 'reserve', contact_owner_reservation_minutes: 1440 }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('contact_owner_available' => true, 'contact_owner_enabled' => false)
    expect(account.reload.settings).to include('contact_owner_enabled' => false, 'contact_owner_auto_set' => false,
                                               'contact_owner_offline_policy' => 'reserve', 'contact_owner_reservation_minutes' => 1440)
  end

  { contact_owner_enabled: 'false', contact_owner_auto_set: [], contact_owner_offline_policy: {},
    contact_owner_reservation_minutes: '5' }.each do |key, value|
    it "rejects malformed #{key} before strong parameters can drop or coerce it" do
      patch account_url, headers: headers, params: { key => value }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.reload.settings).not_to have_key(key.to_s)
    end
  end

  it 'rejects settings from an agent' do
    patch account_url, headers: agent.create_new_auth_token, params: { contact_owner_enabled: false }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'rejects settings outside the plan even with a raw flag' do
    plan.update!(feature_keys: %w[api_and_webhooks])
    account.enable_features!('contact_owner')
    patch account_url, headers: headers, params: { contact_owner_enabled: true }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'supports admin assignment and explicit release' do
    patch contact_url, headers: headers, params: { assigned_agent_id: agent.id }, as: :json
    expect(response).to have_http_status(:ok)
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    patch contact_url, headers: headers, params: { assigned_agent_id: nil }, as: :json
    expect(response).to have_http_status(:ok)
    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'permits agent self-claim and self-release but ignores transfers' do
    agent_headers = agent.create_new_auth_token
    patch contact_url, headers: agent_headers, params: { assigned_agent_id: agent.id }, as: :json
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    patch contact_url, headers: agent_headers, params: { assigned_agent_id: admin.id }, as: :json
    expect(contact.reload.assigned_agent_id).to eq(agent.id)
    patch contact_url, headers: agent_headers, params: { assigned_agent_id: nil }, as: :json
    expect(contact.reload.assigned_agent_id).to be_nil
  end

  it 'does not let an agent take or release another owner' do
    contact.update!(assigned_agent: admin)
    [agent.id, nil].each do |requested|
      patch contact_url, headers: agent.create_new_auth_token, params: { assigned_agent_id: requested }, as: :json
      expect(contact.reload.assigned_agent_id).to eq(admin.id)
    end
  end

  it 'rejects another account user and nonexistent ids without saving other changes' do
    [create(:user).id, User.maximum(:id) + 100].each do |requested|
      patch contact_url, headers: headers, params: { name: 'Rejected', assigned_agent_id: requested }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(contact.reload.name).not_to eq('Rejected')
    end
  end

  ['1', '', false, 1.5, [], {}].each do |requested|
    it "rejects malformed contact owner id #{requested.inspect}" do
      patch contact_url, headers: headers, params: { assigned_agent_id: requested }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'gates API-token writes and dashboard authentication equally while preserving contact reads' do
    contact.update!(assigned_agent: agent)
    account.update!(settings: { contact_owner_enabled: false })
    token = admin.access_token
    patch contact_url, headers: { api_access_token: token.token }, params: { assigned_agent_id: admin.id }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch contact_url, headers: headers, params: { assigned_agent_id: admin.id }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch contact_url, headers: headers, params: { name: 'Allowed' }, as: :json
    expect(response).to have_http_status(:ok)
    get contact_url, headers: headers
    expect(response.parsed_body.dig('payload', 'assigned_agent_id')).to eq(agent.id)
    expect(contact.reload.name).to eq('Allowed')
  end

  it 'rejects disabled filters and sorts and exports before enqueuing' do
    account.update!(settings: { contact_owner_enabled: false })
    payload = [{ attribute_key: 'assigned_agent_id', filter_operator: 'equal_to', values: [agent.id], query_operator: nil }]
    post "#{account_url}/contacts/filter", headers: headers, params: { payload: payload }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Remove the contact owner filter')
    get "#{account_url}/contacts", headers: headers, params: { sort: '-assigned_agent' }
    expect(response).to have_http_status(:unprocessable_entity)
    expect do
      post "#{account_url}/contacts/export", headers: headers, params: { column_names: %w[name assigned_agent] }, as: :json
    end.not_to have_enqueued_job(Account::ContactsExportJob)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'applies owner validation on creation as well as update' do
    post "#{account_url}/contacts", headers: headers, params: { name: 'Created', assigned_agent_id: agent.id }, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.contacts.find_by!(name: 'Created').assigned_agent_id).to eq(agent.id)
    account.update!(settings: { contact_owner_enabled: false })
    expect do
      post "#{account_url}/contacts", headers: headers, params: { name: 'Rejected', assigned_agent_id: agent.id }, as: :json
    end.not_to change(account.contacts, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'explains disabled saved owner filters in Spanish' do
    account.update!(locale: 'es', settings: { contact_owner_enabled: false })
    payload = [{ attribute_key: 'assigned_agent_id', filter_operator: 'is_present', values: [] }]
    post "#{account_url}/contacts/filter", headers: headers, params: { payload: payload }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Quita el filtro', "est\u00e1")
  end

  it 'exposes private-plan availability on show and update without using the public catalog' do
    plan.update!(is_public: false)
    expect(Plan.catalog).not_to include(plan)
    get account_url, headers: headers
    expect(response.parsed_body).to include('contact_owner_available' => true, 'contact_owner_enabled' => true)

    patch account_url, headers: headers, params: { contact_owner_enabled: false }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('contact_owner_available' => true, 'contact_owner_enabled' => false)

    patch account_url, headers: headers, params: { contact_owner_enabled: true }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('contact_owner_available' => true, 'contact_owner_enabled' => true)
  end

  it 'exposes unavailable when an override disables the synchronized flag' do
    account.account_feature_overrides.create!(feature_key: 'contact_owner', enabled: false, reason: 'Review',
                                              expires_at: 1.day.from_now, created_by: admin)
    get account_url, headers: headers

    expect(response.parsed_body).to include('contact_owner_available' => false, 'contact_owner_enabled' => false)
  end

  it 'exposes unavailable outside the plan even when the raw synchronized flag was enabled' do
    plan.update!(feature_keys: %w[api_and_webhooks])
    account.enable_features!('contact_owner')
    get account_url, headers: headers

    expect(response.parsed_body).to include('contact_owner_available' => false, 'contact_owner_enabled' => false)
  end
end
