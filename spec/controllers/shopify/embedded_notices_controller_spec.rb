require 'rails_helper'

RSpec.describe Shopify::EmbeddedNoticesController, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:shop) { 'test-store.myshopify.com' }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, reference_id: shop,
                                         shopify_token_metadata: { shopify_user_id: '123', chathub_admin_user_id: admin.id })
  end
  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', account: account, validate_provider_config: false, sync_templates: false) }
  let(:inbox) { channel.inbox }
  let(:selection) { { name: 'sample_shipping_confirmation', language: 'en_US', body: { '1' => 'order_number' } } }
  let(:config) { { enabled: true, inbox_id: inbox.id, events: { order_created: selection } } }
  let(:payload) do
    { dest: "https://#{shop}", iss: "https://#{shop}/admin", sub: '123', aud: 'local-client',
      exp: 1.minute.from_now.to_i, nbf: 1.minute.ago.to_i }
  end
  let(:headers) { { 'Authorization' => "Bearer #{JWT.encode(payload, 'local-test-secret', 'HS256')}" } }

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('local-test-secret')
    hook
  end

  it 'persists notifications and returns the saved configuration' do
    patch '/shopify/embedded_notices', params: { config: config }, headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(Shopify::NoticeSetting.find_by!(hook: hook)).to be_enabled
    get '/shopify/embedded_notices', headers: headers
    expect(response.parsed_body.fetch('config')).to include('enabled' => true, 'inbox_id' => inbox.id)
  end

  it 'rejects an inbox belonging to another account' do
    other_channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    config[:inbox_id] = other_channel.inbox.id
    patch '/shopify/embedded_notices', params: { config: config }, headers: headers, as: :json

    expect(response).to have_http_status(:not_found)
    expect(Shopify::NoticeSetting.find_by(hook: hook)).to be_nil
  end

  it 'rejects unsupported delivery events' do
    config[:events] = { delivered: selection }
    patch '/shopify/embedded_notices', params: { config: config }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(Shopify::NoticeSetting.find_by(hook: hook)).to be_nil
  end

  it 'rejects an unapproved or unknown template' do
    selection[:name] = 'unapproved_template'
    patch '/shopify/embedded_notices', params: { config: config }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not expose settings to another Shopify user' do
    payload[:sub] = 'different-user'
    get '/shopify/embedded_notices', headers: headers

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).not_to include(account.name)
  end

  it 'rejects unauthenticated notification reads and writes' do
    get '/shopify/embedded_notices'
    expect(response).to have_http_status(:unauthorized)
    patch '/shopify/embedded_notices', params: { config: { enabled: false } }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
