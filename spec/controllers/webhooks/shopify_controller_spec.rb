require 'rails_helper'

RSpec.describe Webhooks::ShopifyController, type: :request do
  let(:account) { create(:account) }
  let(:generation) { SecureRandom.uuid }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, reference_id: shop_domain,
                                         settings: { 'installation_generation' => generation, 'installation_id' => generation })
  end
  let(:shop_domain) { 'feature-gated-shop.myshopify.com' }
  let(:client_secret) { 'shopify-client-secret' }
  let(:payload) { { shop_domain: shop_domain, customer: { id: 194 } } }
  let(:topic) { 'shop/redact' }
  let(:triggered_at) { Time.current.iso8601(6) }
  let(:body) { payload.to_json }
  let(:headers) do
    {
      'CONTENT_TYPE' => 'application/json',
      'X-Shopify-Topic' => topic,
      'X-Shopify-Shop-Domain' => shop_domain,
      'X-Shopify-Event-Id' => SecureRandom.uuid,
      'X-Shopify-Triggered-At' => triggered_at,
      'X-Shopify-Hmac-SHA256' => Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', client_secret, body))
    }
  end

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load)
      .with('ENABLE_SHOPIFY_INTEGRATION', 'false')
      .and_return(true)
    allow(GlobalConfigService).to receive(:load)
      .with('SHOPIFY_CLIENT_SECRET', nil)
      .and_return(client_secret)
  end

  it 'processes the webhook when both feature gates are enabled' do
    hook

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.to change(Integrations::Hook, :count).by(-1)

    expect(response).to have_http_status(:ok)
  end

  it 'persists the signed payload despite conflicting query parameters' do
    hook

    post '/webhooks/shopify?shop_domain=other-shop.myshopify.com&customer[id]=999', params: body, headers: headers

    expect(response).to have_http_status(:ok)
    expect(ShopifyWebhookReceipt.last.shop).to eq(shop_domain)
    expect(ShopifyWebhookReceipt.last.payload).to include('customer' => { 'id' => 194 })
  end

  context 'when the signed body is not valid JSON' do
    let(:body) { 'not json' }

    it 'rejects the webhook without persisting a receipt' do
      expect { post '/webhooks/shopify', params: body, headers: headers }.not_to change(ShopifyWebhookReceipt, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'processes redaction when the installation switch is disabled' do
    hook
    allow(GlobalConfigService).to receive(:load)
      .with('ENABLE_SHOPIFY_INTEGRATION', 'false')
      .and_return(false)

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.to change(Integrations::Hook, :count).by(-1)

    expect(response).to have_http_status(:ok)
  end

  it 'invalidates pending installations during shop redaction even when no hook exists' do
    expect(Shopify::PendingInstallation).to receive(:invalidate_shop!).with(shop: shop_domain)

    post '/webhooks/shopify', params: body, headers: headers
    perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

    expect(response).to have_http_status(:ok)
  end

  it 'authenticates and acknowledges every compliance topic when the installation switch is disabled' do
    allow(GlobalConfigService).to receive(:load)
      .with('ENABLE_SHOPIFY_INTEGRATION', 'false')
      .and_return(false)

    Webhooks::ShopifyController::COMPLIANCE_TOPICS.each do |topic|
      headers['X-Shopify-Topic'] = topic

      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

      expect(response).to have_http_status(:ok)
    end
  end

  it 'processes redaction when the account feature is disabled' do
    hook
    account.disable_features!('shopify_integration')

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.to change(Integrations::Hook, :count).by(-1)

    expect(response).to have_http_status(:ok)
  end

  it 'retains an unprocessed receipt when asynchronous cleanup fails for retry' do
    hook
    privacy = instance_double(Shopify::CustomerPrivacy)
    allow(Shopify::CustomerPrivacy).to receive(:new).and_return(privacy)
    allow(privacy).to receive(:redact_shop).and_raise(StandardError, 'Temporary database failure')

    post '/webhooks/shopify', params: body, headers: headers

    expect(response).to have_http_status(:ok)
    expect { perform_enqueued_jobs(only: Shopify::WebhookProcessingJob) }.to raise_error(StandardError, 'Temporary database failure')
    expect(ShopifyWebhookReceipt.last.processed_at).to be_nil
    expect(hook.reload).to be_enabled
  end

  it 'ignores a delayed redaction from before the current installation' do
    hook.update!(
      settings: hook.settings.merge(
        'connected_at' => (Time.iso8601(triggered_at) + 1.minute).iso8601(6)
      )
    )

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.not_to change(Integrations::Hook, :count)

    expect(hook.reload).to be_enabled
    expect(response).to have_http_status(:ok)
  end

  it 'deletes the hook through the locked lifecycle and purges the redaction payload' do
    previous_receipt = ShopifyWebhookReceipt.create!(shop: shop_domain, event_id: SecureRandom.uuid, topic: 'orders/create', hook: hook,
                                                     installation_generation: generation, occurred_at: Time.iso8601(triggered_at) - 1.minute,
                                                     payload: { 'email' => 'private@example.com' })

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.to change(Integrations::Hook, :count).by(-1)

    expect(Integrations::Hook.exists?(hook.id)).to be(false)
    expect(previous_receipt.reload).to have_attributes(payload: nil, hook_id: nil, outcome: 'redacted')
    expect(ShopifyWebhookReceipt.last).to have_attributes(payload: nil, processed_at: be_present, outcome: 'processed')
    expect(response).to have_http_status(:ok)
  end

  context 'when billing reconciliation fails during shop redaction' do
    let(:account) { create(:account, internal_attributes: { 'billing_provider' => 'shopify', 'signup_source' => 'shopify' }) }
    let(:sync_service) { instance_double(Enterprise::Billing::ShopifySubscriptionSyncService) }

    before do
      hook.update!(access_token: 'local-access-token', shopify_refresh_token: 'local-refresh-token',
                   shopify_token_metadata: { access_token_expires_at: 1.hour.from_now.to_i })
      account.disable_features!('shopify_integration')
      allow(Enterprise::Billing::ShopifySubscriptionSyncService).to receive(:new).with(account: account).and_return(sync_service)
      allow(sync_service).to receive(:perform).and_raise(StandardError, 'sync failed')
    end

    it 'commits revocation before propagating the error and leaves the receipt retryable' do
      post '/webhooks/shopify', params: body, headers: headers

      expect { perform_enqueued_jobs(only: Shopify::WebhookProcessingJob) }.to raise_error(StandardError, 'sync failed')
      expect(hook.reload).to have_attributes(status: 'disabled', access_token: nil, shopify_refresh_token: nil, shopify_token_metadata: {})
      expect(ShopifyWebhookReceipt.last.processed_at).to be_nil

      allow(sync_service).to receive(:perform)
      Shopify::WebhookProcessing.new(receipt: ShopifyWebhookReceipt.last).perform

      expect(Integrations::Hook.exists?(hook.id)).to be(false)
      expect(ShopifyWebhookReceipt.last).to have_attributes(payload: nil, processed_at: be_present)
    end

    context 'with app/uninstalled' do
      let(:topic) { 'app/uninstalled' }
      let(:payload) { { myshopify_domain: shop_domain } }

      it 'commits credential revocation without marking a failed billing sync as processed' do
        post '/webhooks/shopify', params: body, headers: headers

        expect(response).to have_http_status(:internal_server_error)
        expect(hook.reload).to have_attributes(status: 'disabled', access_token: nil, shopify_refresh_token: nil, shopify_token_metadata: {})
        expect(ShopifyWebhookReceipt.last.processed_at).to be_nil
      end
    end
  end

  it 'does not process normal events when the installation switch is disabled' do
    headers['X-Shopify-Topic'] = 'orders/create'
    allow(GlobalConfigService).to receive(:load)
      .with('ENABLE_SHOPIFY_INTEGRATION', 'false')
      .and_return(false)

    post '/webhooks/shopify', params: body, headers: headers
    perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

    expect(response).to have_http_status(:not_found)
  end

  it 'rejects an invalid HMAC without changing account data' do
    hook
    headers['X-Shopify-Hmac-SHA256'] = 'invalid'

    expect do
      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    end.not_to change(Integrations::Hook, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  context 'with an app/uninstalled webhook' do
    let(:topic) { 'app/uninstalled' }
    let(:payload) { { myshopify_domain: shop_domain.upcase } }
    let(:uninstallation_service) { instance_double(Shopify::UninstallationService, perform: nil) }

    it 'delegates the matching hook to the uninstallation lifecycle' do
      hook.update!(settings: {})
      allow(Shopify::UninstallationService).to receive(:new)
        .with(hook: hook, occurred_at: Time.iso8601(triggered_at), delete_hook: false)
        .and_return(uninstallation_service)

      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

      expect(uninstallation_service).to have_received(:perform)
      expect(response).to have_http_status(:ok)
    end

    it 'invalidates pending installations even when no hook exists' do
      expect(Shopify::PendingInstallation).to receive(:invalidate_shop!).with(shop: shop_domain)

      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

      expect(response).to have_http_status(:ok)
    end

    it 'delegates uninstall cleanup when the installation switch is disabled' do
      hook
      allow(GlobalConfigService).to receive(:load)
        .with('ENABLE_SHOPIFY_INTEGRATION', 'false')
        .and_return(false)
      allow(Shopify::UninstallationService).to receive(:new)
        .with(hook: hook, occurred_at: Time.iso8601(triggered_at), delete_hook: false)
        .and_return(uninstallation_service)

      post '/webhooks/shopify', params: body, headers: headers
      perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)

      expect(uninstallation_service).to have_received(:perform)
      expect(response).to have_http_status(:ok)
    end

    it 'rejects an invalid shop domain' do
      allow(Shopify::UninstallationService).to receive(:new)
      invalid_payload = { myshopify_domain: 'not-a-shop.example.com' }.to_json
      invalid_headers = headers.merge(
        'X-Shopify-Shop-Domain' => 'not-a-shop.example.com',
        'X-Shopify-Hmac-SHA256' => Base64.strict_encode64(
          OpenSSL::HMAC.digest('SHA256', client_secret, invalid_payload)
        )
      )

      post '/webhooks/shopify', params: invalid_payload, headers: invalid_headers

      expect(Shopify::UninstallationService).not_to have_received(:new)
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
