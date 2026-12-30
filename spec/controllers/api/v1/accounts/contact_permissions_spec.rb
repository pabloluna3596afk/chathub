require 'rails_helper'

RSpec.describe 'Contact permissions API', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'inbox', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:visible) { create(:contact, account: account, name: 'Visible customer', email: 'visible@local.test', assigned_agent: agent) }
  let!(:hidden) { create(:contact, account: account, name: 'Private customer', phone_number: '+593991234567') }
  let!(:other_account_contact) { create(:contact) }
  let(:headers) { agent.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/contacts" }

  it 'limits the list and count to visible contacts' do
    get url, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].pluck('id')).to eq([visible.id])
    expect(response.parsed_body.dig('meta', 'count')).to eq(1)
    expect(response.body).not_to include(hidden.name)
  end

  %w[search].each do |endpoint|
    it "excludes hidden identities from #{endpoint}" do
      get "#{url}/#{endpoint}", headers: headers, params: { q: hidden.phone_number }
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload']).to be_empty
      expect(response.body).not_to include(hidden.name)
    end
  end

  it 'excludes hidden contacts from global search' do
    get "/api/v1/accounts/#{account.id}/search/contacts", headers: headers, params: { q: 'customer' }
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(hidden.name)
    expect(response.body).to include(visible.name)
  end

  it 'returns 404 for both hidden and foreign IDs' do
    [hidden, other_account_contact].each do |contact|
      get "#{url}/#{contact.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include(contact.name)
    end
  end

  it 'does not edit a hidden contact' do
    patch "#{url}/#{hidden.id}", headers: headers, params: { name: 'Changed' }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(hidden.reload.name).to eq('Private customer')
  end

  it 'applies the same visibility to a personal API key' do
    account.enable_features!('api_and_webhooks')
    get "#{url}/#{hidden.id}", headers: { api_access_token: agent.access_token.token }
    expect(response).to have_http_status(:not_found)
    get "#{url}/#{visible.id}", headers: { api_access_token: agent.access_token.token }
    expect(response).to have_http_status(:ok)
  end

  [true, false].each do |owner_enabled|
    it "assigns a manual contact to its restricted creator with contact_owner_enabled=#{owner_enabled}" do
      plan = Plan.create!(name: 'Contact owner', slug: 'contact-owner', feature_keys: ['contact_owner'])
      account.update!(plan: plan, settings: account.settings.merge('contact_owner_enabled' => owner_enabled))
      account.enable_features!('contact_owner')
      expect do
        post url, headers: headers, params: { name: 'Unlinked', email: 'unlinked@local.test', manual_creation: true }, as: :json
      end.to change(account.contacts, :count).by(1)
      expect(response).to have_http_status(:ok)
      contact = account.contacts.find_by!(email: 'unlinked@local.test')
      expect(contact.assigned_agent_id).to eq(agent.id)
      get "#{url}/#{contact.id}", headers: headers
      expect(response).to have_http_status(:ok)
      expect(account.reload.contact_owner_enabled?).to eq(owner_enabled)
    end
  end

  it 'creates a contact in an authorized inbox before a conversation exists' do
    create(:inbox_member, inbox: inbox, user: agent)
    expect do
      post url, headers: headers, params: { name: 'Linked', email: 'linked@local.test', inbox_id: inbox.id }, as: :json
    end.to change(account.contacts, :count).by(1)
    expect(response).to have_http_status(:ok)
    contact = account.contacts.find_by!(email: 'linked@local.test')
    expect(contact.contact_inboxes.pluck(:inbox_id)).to eq([inbox.id])
  end

  %w[notes labels conversations contactable_inboxes duplicates attachments calendar_events].each do |endpoint|
    it "hides the #{endpoint} of an inaccessible contact" do
      get "#{url}/#{hidden.id}/#{endpoint}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include(hidden.name)
    end
  end

  it 'does not create a duplicate or disclose a hidden identity for a new message' do
    expect do
      post url, headers: headers, params: { name: 'Another name', phone_number: hidden.phone_number }, as: :json
    end.not_to change(account.contacts, :count)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq(I18n.t('errors.contacts.hidden_identity'))
    expect(response.body).not_to include(hidden.name)
  end

  it 'does not attach a hidden contact to a new conversation' do
    create(:inbox_member, inbox: inbox, user: agent)
    expect do
      post "/api/v1/accounts/#{account.id}/conversations", headers: headers,
                                                           params: { contact_id: hidden.id, inbox_id: inbox.id }, as: :json
    end.not_to change(account.conversations, :count)
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects a bulk selection containing a hidden ID before queueing it' do
    expect do
      post "/api/v1/accounts/#{account.id}/bulk_actions", headers: headers,
                                                          params: { type: 'Contact', ids: [hidden.id], labels: { add: ['test'] } }, as: :json
    end.not_to have_enqueued_job(Contacts::BulkActionJob)
    expect(response).to have_http_status(:not_found)
  end

  it 'applies account setting changes without requiring a new session' do
    account.update!(settings: { agent_contact_visibility: 'all' })
    get "#{url}/#{hidden.id}", headers: headers
    expect(response).to have_http_status(:ok)
    account.update!(settings: { agent_contact_visibility: 'inbox' })
    get "#{url}/#{hidden.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end

  it 'lets the administrator save the basic permissions without a plan feature' do
    patch "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token,
                                            params: { agent_contact_visibility: 'all', agent_contact_export: false }, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.settings).to include('agent_contact_visibility' => 'all', 'agent_contact_export' => false)
  end

  it 'prevents agents from changing their permissions' do
    patch "/api/v1/accounts/#{account.id}", headers: headers,
                                            params: { agent_contact_visibility: 'all' }, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(account.reload.settings['agent_contact_visibility']).to eq('inbox')
  end

  [{ agent_contact_visibility: 'all_contacts' }, { agent_contact_export: 'true' }, { agent_contact_export: nil }].each do |invalid|
    it "rejects malformed permission settings #{invalid}" do
      patch "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, params: invalid, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
