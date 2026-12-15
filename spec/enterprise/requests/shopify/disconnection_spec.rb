require 'rails_helper'

RSpec.describe 'Shopify voluntary disconnection', type: :request do
  let(:account) do
    create(:account, internal_attributes: { billing_provider: 'shopify', signup_source: 'shopify' },
                     custom_attributes: { plan_name: 'Shopify Basic', subscription_status: 'active',
                                          shopify_subscription_snapshot: { state: 'active', plan_handles: ['shopify-basic'],
                                                                           shop_domain: 'test-store.myshopify.com' } })
  end
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:session_token) do
    JWT.encode({ dest: 'https://test-store.myshopify.com', iss: 'https://test-store.myshopify.com/admin',
                 sub: '123', aud: 'local-client', exp: 1.minute.from_now.to_i, nbf: 1.minute.ago.to_i }, 'local-secret', 'HS256')
  end
  let!(:hook) do
    create(:integrations_hook, :shopify, account: account, reference_id: 'test-store.myshopify.com',
                                         settings: { installation_generation: SecureRandom.uuid },
                                         access_token: 'private-access', shopify_refresh_token: 'private-refresh',
                                         shopify_token_metadata: { shopify_user_id: '123', chathub_admin_user_id: admin.id })
  end

  before do
    account.enable_features!('shopify_integration', 'audit_logs')
    create(:installation_config, name: 'CHATWOOT_SHOPIFY_PLANS', locked: true,
                                 value: [{ name: 'Shopify Basic', handle: 'shopify-basic', features: ['audit_logs'], limits: {} }])
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('local-secret')
  end

  it 'keeps billing credentials and the active plan when the CRM rejects a billing-owned hook deletion' do
    attributes = account.reload.custom_attributes.deep_dup
    delete "/api/v1/accounts/#{account.id}/integrations/shopify", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.fetch('error')).to eq('Shopify-billed integrations must be managed in Shopify')
    expect(hook.reload).to have_attributes(status: 'enabled', access_token: 'private-access', shopify_refresh_token: 'private-refresh')
    expect(account.reload).to be_active
    expect(account.custom_attributes).to eq(attributes)
    expect(account).to be_feature_enabled('audit_logs')
  end

  it 'preserves the active plan when disconnecting from Shopify Admin' do
    expect(Enterprise::Billing::ShopifySubscriptionSyncService).not_to receive(:new)
    attributes = account.reload.custom_attributes.deep_dup
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: { Authorization: "Bearer #{session_token}" }, as: :json

    expect(response).to have_http_status(:no_content), response.body
    expect(hook.reload).to have_attributes(status: 'disabled', access_token: nil, shopify_refresh_token: nil)
    expect(account.reload).to be_active
    expect(account.custom_attributes).to eq(attributes)
    expect(account).to be_feature_enabled('audit_logs')
  end

  it 'can reconnect the same store without changing billing entitlements' do
    attributes = account.reload.custom_attributes.deep_dup
    allow(Chatwoot).to receive(:encryption_configured?).and_return(true)
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: { Authorization: "Bearer #{session_token}" }, as: :json
    expect(response).to have_http_status(:no_content)
    previous_generation = hook.reload.settings.fetch('installation_generation')
    credentials = { 'access_token' => 'new-access', 'refresh_token' => 'new-refresh',
                    'scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',') }
    connected = Shopify::Installation.with_shop_lock(hook.reference_id) do
      Shopify::Installation.connect!(account: account.reload, shop: hook.reference_id, credentials: credentials)
    end

    expect(connected).to have_attributes(id: hook.id, status: 'enabled', access_token: 'new-access', shopify_refresh_token: 'new-refresh')
    expect(connected.settings.fetch('installation_generation')).not_to eq(previous_generation)
    expect(account.reload).to be_active
    expect(account.custom_attributes).to eq(attributes)
  end
end
