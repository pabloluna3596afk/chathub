require 'rails_helper'

RSpec.describe Shopify::CallbacksController, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:code) { SecureRandom.hex(10) }
  let(:shop) { 'my-store.myshopify.com' }
  let(:frontend_url) { 'http://www.example.com' }
  let(:secret) { 'local-oauth-secret' }
  let(:state) { ShopifyInstallationIntent.issue!(shop: shop, account: account, user: admin) }
  let(:oauth_params) { { code: code, state: state, shop: shop, timestamp: Time.current.to_i.to_s, host: 'local' } }
  let(:signed_params) do
    oauth_params.merge(hmac: OpenSSL::HMAC.hexdigest('SHA256', secret, oauth_params.sort.map { |key, value| "#{key}=#{value}" }.join('&')))
  end
  let(:response_body) do
    { access_token: 'local-access-token', refresh_token: 'local-refresh-token', expires_in: 86_400,
      refresh_token_expires_in: 2_592_000, scope: 'read_customers,read_orders,read_fulfillments' }
  end

  around do |example|
    with_modified_env('FRONTEND_URL' => frontend_url,
                      'ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => 'shopify-test-primary',
                      'ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY' => 'shopify-test-deterministic',
                      'ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT' => 'shopify-test-salt') do
      key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-test-primary'))
      provider = ActiveRecord::Encryption::KeyProvider.new([key])
      ActiveRecord::Encryption.with_encryption_context(key_provider: provider) { example.run }
    end
  end

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return(secret)
    stub_request(:post, "https://#{shop}/admin/oauth/access_token")
      .to_return(status: 200, body: response_body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  it 'consumes the account-bound nonce and creates an integration with expiring credentials' do
    expect { get shopify_callback_path, params: signed_params }.to change(Integrations::Hook, :count).by(1)

    hook = account.hooks.find_by!(app_id: 'shopify')
    expect(hook).to have_attributes(access_token: 'local-access-token', shopify_refresh_token: 'local-refresh-token', reference_id: shop)
    expect(hook.settings).to include('scope' => response_body[:scope], 'connected_at' => be_present, 'installation_generation' => be_present)
    expect(ShopifyInstallationIntent.lookup!(state).consumed_at).to be_present
    expect(response).to redirect_to("#{frontend_url}/app/accounts/#{account.id}/settings/integrations/shopify")
  end

  it 'reconnects a retained hook and ignores an older uninstall' do
    hook = create(:integrations_hook, :shopify, account: account, reference_id: shop, status: :disabled)
    expect { get shopify_callback_path, params: signed_params }.not_to change(Integrations::Hook, :count)

    expect(hook.reload).to be_enabled
    expect(hook.access_token).to eq('local-access-token')
    expect(Shopify::UninstallationService.new(hook: hook, occurred_at: 2.days.ago).perform).to eq(:stale)
    expect(hook.reload).to be_enabled
  end

  it 'rejects a callback with a missing code without consuming the nonce' do
    get shopify_callback_path, params: signed_params.except(:code)
    expect(response).to redirect_to("#{frontend_url}/app?shopify_error=authorization_failed")
    expect(ShopifyInstallationIntent.lookup!(state).consumed_at).to be_nil
  end

  it 'rejects an invalid exchange without creating an integration' do
    stub_request(:post, "https://#{shop}/admin/oauth/access_token")
      .to_return(status: 400, body: { error: 'invalid_grant' }.to_json, headers: { 'Content-Type' => 'application/json' })
    expect { get shopify_callback_path, params: signed_params }.not_to change(Integrations::Hook, :count)
    expect(response).to redirect_to("#{frontend_url}/app?shopify_error=authorization_failed")
  end

  it 'rejects an unknown installation nonce' do
    oauth_params[:state] = SecureRandom.hex(32)
    get shopify_callback_path, params: signed_params
    expect(response).to redirect_to("#{frontend_url}/app?shopify_error=authorization_failed")
  end

  it 'rejects installation without encryption configuration without consuming the nonce' do
    with_modified_env('ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => nil) do
      expect { get shopify_callback_path, params: signed_params }.not_to change(Integrations::Hook, :count)

      expect(response).to redirect_to("#{frontend_url}/app?shopify_error=authorization_failed")
      expect(ShopifyInstallationIntent.lookup!(state).consumed_at).to be_nil
    end
  end
end
