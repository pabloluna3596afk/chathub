require 'rails_helper'

RSpec.describe Shopify::HomeController, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:shop) { 'test-store.myshopify.com' }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, reference_id: shop,
                                         shopify_token_metadata: { shopify_user_id: '123', chathub_admin_user_id: admin.id })
  end
  let(:payload) do
    { dest: "https://#{shop}", iss: "https://#{shop}/admin", sub: '123', aud: 'local-client',
      exp: 1.minute.from_now.to_i, nbf: 1.minute.ago.to_i }
  end
  let(:token) { JWT.encode(payload, 'local-test-secret', 'HS256') }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }

  around do |example|
    with_modified_env('FRONTEND_URL' => 'http://www.example.com') { example.run }
  end

  before do
    allow(ViteRuby.instance.manifest).to receive(:vite_client_src).and_return(nil)
    allow(ViteRuby.instance.manifest).to receive(:resolve_entries).and_return(scripts: [], imports: [], stylesheets: [])
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('local-test-secret')
  end

  %w[home notices privacy help].each do |page|
    it "renders the #{page} shell without disclosing account data" do
      hook
      get '/shopify/home', params: { page: page, locale: 'es' }

      expect(response).to have_http_status(:ok), response.body
      expect(response.body).to include('s-app-nav', 'polaris-2.js', 'lang="es"')
      expect(response.body).not_to include(account.name, 'local-test-secret')
      expect(response.headers['Cache-Control']).to include('no-store')
    end
  end

  it 'returns the linked account for the verified Shopify administrator' do
    hook
    get '/shopify/home/status', headers: headers

    expect(response.parsed_body).to include('authorized' => true, 'account' => { 'id' => account.id, 'name' => account.name })
    expect(response.body).not_to include(hook.access_token)
  end

  it 'does not expose account details to a different Shopify user' do
    hook
    payload[:sub] = 'another-user'
    get '/shopify/home/status', headers: headers

    expect(response.parsed_body).to eq('shop' => shop, 'connected' => true, 'authorized' => false)
  end

  it 'rejects an expired signed session' do
    payload[:exp] = 1.minute.ago.to_i
    get '/shopify/home/status', headers: headers

    expect(response).to have_http_status(:unauthorized)
  end

  it 'rejects a session for another application' do
    payload[:aud] = 'another-client'
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires a token for every private endpoint' do
    get '/shopify/home/status'
    expect(response).to have_http_status(:unauthorized)
    post '/shopify/home/link', as: :json
    expect(response).to have_http_status(:unauthorized)
    delete '/shopify/home/disconnect', params: { confirmed: true }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires explicit boolean confirmation before disconnecting' do
    hook
    delete '/shopify/home/disconnect', params: { confirmed: 'true' }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(hook.reload).to be_enabled
  end

  it 'disconnects through the existing service and preserves another store' do
    hook
    other = create(:integrations_hook, :shopify, reference_id: 'other-store.myshopify.com')
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:no_content)
    expect(hook.reload).to be_disabled
    expect(hook.access_token).to be_nil
    expect(other.reload).to be_enabled
    get '/shopify/embedded_notices', headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it 'prevents a different Shopify user from disconnecting the store' do
    hook
    payload[:sub] = 'another-user'
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(hook.reload).to be_enabled
  end

  it 'rejects revoked ChatHub administration permissions' do
    hook
    account.account_users.find_by!(user: admin).update!(role: :agent)
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(hook.reload).to be_enabled
  end
end
