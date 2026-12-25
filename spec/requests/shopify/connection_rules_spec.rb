require 'rails_helper'

# One example per row of docs-crm/pm-codex/shopify-revision/FLUJO-CONEXION-APPS.md that the server can prove.
RSpec.describe 'Shopify connection rules', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:shop) { 'new-store.myshopify.com' }
  let(:path) { "/api/v1/accounts/#{account.id}/integrations/shopify" }
  let(:credentials) do
    { 'access_token' => 'new-token', 'refresh_token' => 'new-refresh', 'scope' => 'read_customers,read_orders',
      'access_token_expires_at' => 1.day.from_now.to_i, 'refresh_token_expires_at' => 30.days.from_now.to_i }
  end

  around do |example|
    with_modified_env('ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => 'shopify-test-primary',
                      'ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY' => 'shopify-test-deterministic',
                      'ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT' => 'shopify-test-salt') do
      key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-test-primary'))
      provider = ActiveRecord::Encryption::KeyProvider.new([key])
      ActiveRecord::Encryption.with_encryption_context(key_provider: provider) { example.run }
    end
  end

  before do
    [account, other_account].each { |item| item.enable_features!('shopify_integration') }
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('client-1')
  end

  def issue(shop_name = shop)
    ShopifyInstallationIntent.issue!(shop: shop_name, credentials: credentials)
  end

  def start_session(user = admin)
    get "#{path}/link_session", headers: user.create_new_auth_token, as: :json
  end

  def link(nonce, user: admin, replace: nil)
    body = { nonce: nonce }
    body[:replace] = true if replace
    post "#{path}/link", params: body, headers: user.create_new_auth_token, as: :json
  end

  it '[fila 1 / fila 14] connects and answers with the store app address built from the verified store' do
    nonce = issue
    start_session
    link(nonce)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('connected' => true, 'shop' => shop,
                                            'return_url' => "https://#{shop}/admin/apps/client-1")
  end

  it '[fila 14] the preview also carries that address, and never one taken from the request' do
    nonce = issue
    post "#{path}/link_preview", params: { nonce: nonce, return_url: 'https://evil.example', shop: 'evil.myshopify.com' },
                                 headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body.fetch('return_url')).to eq("https://#{shop}/admin/apps/client-1")
  end

  it '[fila 14] gives no address when the application id is not configured' do
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return(nil)
    nonce = issue
    start_session
    link(nonce)

    expect(response.parsed_body.fetch('return_url')).to be_nil
  end

  it '[fila 6] an agent who is not an administrator cannot start or connect' do
    start_session(agent)
    expect(response).to have_http_status(:unauthorized)
    link(issue, user: agent)
    expect(response).to have_http_status(:unauthorized)
    expect(account.hooks.where(app_id: 'shopify')).to be_empty
  end

  it '[fila 7] connects a new store after the account disconnected another one' do
    create(:integrations_hook, :shopify, account: account, reference_id: 'old-store.myshopify.com', status: :disabled)
    nonce = issue
    start_session
    link(nonce)

    expect(response).to have_http_status(:ok)
    expect(account.hooks.find_by(app_id: 'shopify')).to have_attributes(reference_id: shop, status: 'enabled')
  end

  it '[fila 8] another active store asks to replace first and replaces only when confirmed' do
    create(:integrations_hook, :shopify, account: account, reference_id: 'old-store.myshopify.com')
    nonce = issue
    post "#{path}/link_preview", params: { nonce: nonce }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.fetch('replaces')).to eq('old-store.myshopify.com')

    start_session
    link(nonce)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.fetch('code')).to eq('replace_required')

    link(nonce, replace: true)
    expect(response).to have_http_status(:ok)
    expect(account.hooks.find_by(app_id: 'shopify').reference_id).to eq(shop)
  end

  it '[fila 9] a store active in another account says so, and nothing changes' do
    create(:integrations_hook, :shopify, account: other_account, reference_id: shop)
    nonce = issue
    post "#{path}/link_preview", params: { nonce: nonce }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.fetch('code')).to eq('shop_in_use')
    expect(other_account.hooks.find_by(app_id: 'shopify')).to be_enabled
  end

  [1, 'true', 'yes'].each do |replacement|
    it "rejects #{replacement.inspect} as a replacement confirmation without consuming the permission" do
      hook = create(:integrations_hook, :shopify, account: account, reference_id: 'old-store.myshopify.com')
      nonce = issue
      start_session

      post "#{path}/link", params: { nonce: nonce, replace: replacement }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(hook.reload.reference_id).to eq('old-store.myshopify.com')
      expect(ShopifyInstallationIntent.lookup!(nonce).consumed_at).to be_nil
    end
  end

  it '[fila 10] an expired permission asks to open ChatHub from Shopify again' do
    nonce = issue
    ShopifyInstallationIntent.lookup!(nonce).update!(expires_at: 1.minute.ago)
    start_session
    link(nonce)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.fetch('code')).to eq('expired')
  end

  it '[fila 10 / R1] a permission works once: the second use is refused' do
    nonce = issue
    start_session
    link(nonce)
    expect(response).to have_http_status(:ok)
    link(nonce)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.fetch('code')).to eq('expired')
  end

  it '[R1] a permission for one store does not connect another' do
    nonce = issue('first-store.myshopify.com')
    start_session
    link(nonce)

    expect(account.hooks.find_by(app_id: 'shopify').reference_id).to eq('first-store.myshopify.com')
  end

  it '[fila 11] sending the confirmation twice at once leaves one connection' do
    nonce = issue
    start_session
    2.times { link(nonce) }

    expect(account.hooks.where(app_id: 'shopify').count).to eq(1)
    expect(Integrations::Hook.where(app_id: 'shopify', reference_id: shop).count).to eq(1)
  end

  it '[fila 12] uninstall and reinstall connects again' do
    start_session
    link(issue)
    expect(response).to have_http_status(:ok)
    Shopify::DisconnectionService.new(hook: account.hooks.find_by!(app_id: 'shopify')).perform

    link(issue)

    expect(response).to have_http_status(:ok)
    expect(account.hooks.find_by(app_id: 'shopify')).to have_attributes(reference_id: shop, status: 'enabled')
  end

  it '[R11] a failure is logged with its reason and without keys or permissions' do
    allow(Rails.logger).to receive(:warn)
    nonce = issue
    ShopifyInstallationIntent.lookup!(nonce).update!(expires_at: 1.minute.ago)
    start_session
    link(nonce)

    expect(Rails.logger).to have_received(:warn).with(a_string_matching(/link failed .*code=expired/)).at_least(:once)
    expect(Rails.logger).not_to have_received(:warn).with(a_string_including(nonce))
    expect(Rails.logger).not_to have_received(:warn).with(a_string_including('new-token'))
  end

  it '[punto 3] an error that cannot be fixed still carries the way back, built from the permission\'s store' do
    create(:integrations_hook, :shopify, account: other_account, reference_id: shop)
    nonce = issue
    post "#{path}/link_preview", params: { nonce: nonce, return_url: 'https://evil.example' },
                                 headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to include('code' => 'shop_in_use', 'return_url' => "https://#{shop}/admin/apps/client-1")
  end

  it '[punto 3] an expired permission also carries it, and an unknown one carries nothing' do
    nonce = issue
    ShopifyInstallationIntent.lookup!(nonce).update!(expires_at: 1.minute.ago)
    start_session
    link(nonce)
    expect(response.parsed_body).to include('code' => 'expired', 'return_url' => "https://#{shop}/admin/apps/client-1")

    link('b' * 64)
    expect(response.parsed_body).to include('code' => 'expired')
    expect(response.parsed_body).not_to have_key('return_url')
  end
end
