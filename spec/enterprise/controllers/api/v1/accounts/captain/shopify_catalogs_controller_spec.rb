require 'rails_helper'

RSpec.describe 'Captain Shopify catalog', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/captain/assistants/#{assistant.id}/shopify_catalog" }

  before do
    account.enable_features!('captain_integration', 'captain_integration_v2', 'shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
  end

  it 'returns disabled live defaults without a connection' do
    get url, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('enabled' => false, 'source' => 'live', 'connected' => false,
                                            'reconnect_required' => false, 'sync_status' => 'idle', 'product_count' => 0)
  end

  it 'requires authentication' do
    get url
    expect(response).to have_http_status(:unauthorized)
  end

  [[:get, '', {}], [:patch, '', { enabled: true, source: 'live' }],
   [:post, '/search', { query: 'Camisa' }], [:post, '/sync', {}]].each do |verb, suffix, payload|
    it "requires administrators for #{verb} #{suffix}" do
      public_send(verb, "#{url}#{suffix}", params: payload, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['error']).to eq('You are not authorized to do this action')
    end
  end

  it 'isolates assistants by account' do
    foreign = create(:captain_assistant)
    get url.sub("assistants/#{assistant.id}", "assistants/#{foreign.id}"), headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'does not expose internal assistants' do
    assistant.update!(config: assistant.config.merge('internal' => true))
    get url, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'persists only catalog settings and preserves unrelated config' do
    assistant.update!(config: assistant.config.merge('product_name' => 'Clothes'))
    patch url, params: { enabled: true, source: 'synced' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(assistant.reload.config).to include('product_name' => 'Clothes', 'shopify_catalog' => { 'enabled' => true, 'source' => 'synced' })
  end

  [nil, 'true', 1, {}, []].each do |value|
    it "rejects enabled=#{value.inspect}" do
      patch url, params: { enabled: value, source: 'live' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(assistant.reload.config).not_to have_key('shopify_catalog')
    end
  end

  it 'rejects an unknown source' do
    patch url, params: { enabled: true, source: 'unknown' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  [nil, '', ' ', 12, {}, [], 'a' * 201].each do |value|
    it "rejects query=#{value.inspect}" do
      post "#{url}/search", params: { query: value }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'requires the intersection of Captain and Shopify features' do
    account.disable_features!('captain_integration')
    get url, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
    account.enable_features!('captain_integration')
    account.disable_features!('shopify_integration')
    get url, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
  end

  context 'with an old scope installation' do
    before do
      create(:integrations_hook, :shopify, account: account, settings: {
               'scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(','), 'installation_generation' => 'old'
             })
    end

    it 'reports reconnection without breaking settings or returning products' do
      get url, headers: admin.create_new_auth_token
      expect(response.parsed_body).to include('connected' => true, 'reconnect_required' => true)
      post "#{url}/search", params: { query: 'Camisa' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body).to include('products' => [], 'reconnect_required' => true)
    end

    it 'does not enqueue sync without product scopes' do
      expect { post "#{url}/sync", headers: admin.create_new_auth_token }.not_to have_enqueued_job(Shopify::CatalogSyncJob)
      expect(response).to have_http_status(:accepted)
      expect(response.parsed_body['reconnect_required']).to be(true)
    end

    it 'returns a safe provider error for an authorized catalog search' do
      hook = account.hooks.find_by!(app_id: 'shopify')
      hook.update!(settings: hook.settings.merge('scope' => Shopify::IntegrationHelper::OAUTH_SCOPES.join(',')))
      client = instance_double(Shopify::Catalog::Client)
      allow(Shopify::Catalog::Client).to receive(:new).and_return(client)
      allow(client).to receive(:page).and_raise(Shopify::Catalog::Client::Error, 'private provider details')
      post "#{url}/search", params: { query: 'Camisa' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to eq('error' => 'catalog_unavailable')
    end
  end
end
