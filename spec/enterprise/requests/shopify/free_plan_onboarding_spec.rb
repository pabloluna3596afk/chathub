require 'rails_helper'

RSpec.describe 'Shopify installation with the default catalog plan', type: :request do
  let!(:gratis) do
    Plan.create!(name: 'Gratis', slug: 'gratis', is_default_trial: true, feature_keys: ['shopify_integration'],
                 max_human_agents: 1, max_inboxes: 1, captain_copilot_responses: 0, captain_internal_calls: 0)
  end
  let(:shop) { 'new-merchant.myshopify.com' }
  let(:token) do
    JWT.encode({ dest: "https://#{shop}", iss: "https://#{shop}/admin", sub: '123', aud: 'local-client',
                 exp: 1.minute.from_now.to_i, nbf: 1.minute.ago.to_i }, 'local-secret', 'HS256')
  end

  around do |example|
    with_modified_env('ENABLE_ACCOUNT_SIGNUP' => 'true', 'ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => 'shopify-test-primary',
                      'ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY' => 'shopify-test-deterministic',
                      'ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT' => 'shopify-test-salt') do
      key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-test-primary'))
      provider = ActiveRecord::Encryption::KeyProvider.new([key])
      ActiveRecord::Encryption.with_encryption_context(key_provider: provider) { example.run }
    end
  end

  before do
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('local-secret')
  end

  it 'installs, signs up, confirms, connects and reads an order without per-account grants or payment' do # rubocop:disable RSpec/MultipleExpectations
    stub_request(:post, "https://#{shop}/admin/oauth/access_token").to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { access_token: 'local-access', refresh_token: 'local-refresh', expires_in: 86_400,
              refresh_token_expires_in: 2_592_000, scope: Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',') }.to_json
    )
    post '/shopify/home/link', headers: { Authorization: "Bearer #{token}" }, as: :json
    expect(response).to have_http_status(:ok)
    nonce = URI.parse(response.parsed_body.fetch('link_url')).fragment.delete_prefix('shopify_link=')

    registration = { account_name: 'Demo merchant', user_full_name: 'Demo administrator',
                     email: 'merchant@example.test', password: 'Password1!' }
    post '/api/v1/accounts', params: registration, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.headers['access-token']).to be_nil
    user = User.find_by!(email: 'merchant@example.test')
    account = user.accounts.sole
    expect(account).to be_feature_shopify_integration
    expect(account).not_to be_feature_integrations
    expect(account).not_to be_feature_audit_logs
    expect(account.billing_provider).to eq('stripe')
    expect(account.signup_source).to eq('chatwoot')

    post '/auth/confirmation', params: { confirmation_token: user.confirmation_token }, as: :json
    expect(response).to have_http_status(:ok)
    expect(user.reload).to be_confirmed
    headers = response.headers.slice('access-token', 'token-type', 'client', 'expiry', 'uid')
    path = "/api/v1/accounts/#{account.id}/integrations/shopify"
    get "#{path}/link_session", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    csrf_token = response.parsed_body.fetch('csrf_token')
    post "#{path}/link", params: { nonce: nonce }, headers: headers.merge('X-CSRF-Token' => csrf_token), as: :json
    expect(response).to have_http_status(:ok)
    expect(account.hooks.find_by!(app_id: 'shopify')).to be_enabled

    contact = create(:contact, account: account, email: 'shopper@example.test')
    conversation = create(:conversation, account: account, contact: contact, inbox: create(:inbox, account: account))
    order = { legacyResourceId: '1042', name: '#1042', email: contact.email, createdAt: Time.current.iso8601,
              displayFinancialStatus: 'PAID', displayFulfillmentStatus: 'UNFULFILLED', fulfillments: [],
              lineItems: { nodes: [], pageInfo: { hasNextPage: false, endCursor: nil } },
              totalPriceSet: { shopMoney: { amount: '89.90', currencyCode: 'USD' } } }
    customer = { id: 'gid://shopify/Customer/111', displayName: 'Demo shopper',
                 email: contact.email, phone: nil, orders: { nodes: [order], pageInfo: { hasNextPage: false, endCursor: nil } } }
    stub_request(:post, "https://#{shop}/admin/api/#{Shopify::ApiContext::API_VERSION}/graphql.json").to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { data: { customers: { nodes: [customer] } } }.to_json
    )
    get "#{path}/orders", params: { contact_id: contact.id, conversation_id: conversation.display_id }, headers: headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch('orders').sole.fetch('name')).to eq('#1042')
    expect(Enterprise::Billing::ShopifySubscriptionSyncService.new(account: account).perform).to be_nil
    expect(account.reload).to be_active
    expect(account.plan).to eq(gratis)
    expect(account.usage_limits).to include(agents: 1, inboxes: 1)
  end
end
