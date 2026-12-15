require 'rails_helper'

RSpec.describe 'Shopify notice delivery', type: :request do
  let(:account) { create(:account) }
  let(:generation) { SecureRandom.uuid }
  let(:secret) { 'synthetic-webhook-secret' }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, settings: {
             'installation_generation' => generation, 'installation_id' => generation,
             'scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',')
           })
  end
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false,
                              message_templates: [template])
  end
  let(:template) do
    { 'name' => 'order_notice', 'language' => 'en', 'status' => 'APPROVED',
      'components' => [{ 'type' => 'BODY', 'text' => 'Order {{1}}: {{2}}' }] }
  end
  let(:contact) { create(:contact, account: account, phone_number: '+12025550123') }
  let(:setting) do
    Shopify::NoticeSetting.create!(hook: hook, inbox: channel.inbox, enabled: true, events: {
                                     'order_created' => { 'name' => 'order_notice', 'language' => 'en',
                                                          'body' => { '1' => 'name', '2' => 'order_number' } },
                                     'fulfillment_updated' => { 'name' => 'order_notice', 'language' => 'en',
                                                                'body' => { '1' => 'name', '2' => 'shipment_status' } }
                                   })
  end
  let(:consent) do
    Shopify::NoticeConsent.create!(hook: hook, generation: generation, contact: contact, granted: true,
                                   customer_key: Shopify::NoticeConsent.customer_key(hook, 'gid://shopify/Customer/194'),
                                   evidence: { phone_number: contact.phone_number }.to_json)
  end
  let(:order) { { 'id' => 901, 'customer' => { 'id' => 194 }, 'name' => '#1001', 'order_number' => 1001 } }
  let(:fulfillment) do
    { 'id' => 902, 'order_id' => 901, 'status' => 'success', 'shipment_status' => 'in_transit', 'tracking_number' => 'TEST123' }
  end
  let(:provider_url) { %r{https://graph.facebook.com/v\d+\.\d+/123456789/messages} }
  let(:transport) do
    stub_request(:post, provider_url)
      .to_return(status: 200, body: { messages: [{ id: 'wamid.synthetic' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return(secret)
    setting
    consent
    ContactInbox.create!(contact: contact, inbox: channel.inbox, source_id: contact.phone_number.delete_prefix('+'))
    transport
  end

  def receive_webhook(payload, topic = 'orders/create', event_id: SecureRandom.uuid, occurred_at: Time.current, send_messages: true)
    body = payload.to_json
    post '/webhooks/shopify', params: body, headers: {
      'CONTENT_TYPE' => 'application/json', 'X-Shopify-Topic' => topic, 'X-Shopify-Shop-Domain' => hook.reference_id,
      'X-Shopify-Event-Id' => event_id, 'X-Shopify-Triggered-At' => occurred_at.iso8601(6),
      'X-Shopify-Hmac-SHA256' => Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', secret, body))
    }
    perform_enqueued_jobs(only: Shopify::WebhookProcessingJob)
    perform_enqueued_jobs(only: Shopify::PrepareNoticeJob)
    perform_enqueued_jobs(only: SendReplyJob) if send_messages
  end

  it 'rejects an invalid HMAC without persisting or sending' do
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('different-secret')
    receive_webhook(order)

    expect(response).to have_http_status(:unauthorized)
    expect(ShopifyWebhookReceipt.count).to eq(0)
    expect(Shopify::NoticeDelivery.count).to eq(0)
    expect(transport).not_to have_been_requested
  end

  it 'sends once through the WhatsApp provider and records the message even across event IDs' do
    event_id = SecureRandom.uuid
    receive_webhook(order, event_id: event_id)
    receive_webhook(order, event_id: event_id)
    receive_webhook(order)

    expect(response).to have_http_status(:ok)
    expect(Shopify::NoticeDelivery.count).to eq(1)
    delivery = Shopify::NoticeDelivery.last
    expect(delivery).to have_attributes(status: 'sent', data: nil)
    expect(delivery.message).to have_attributes(content: 'Order #1001: 1001', source_id: 'wamid.synthetic')
    expect(delivery.message.conversation.contact).to eq(contact)
    expect(transport).to have_been_requested.once
    SendReplyJob.perform_now(delivery.message_id)
    expect(transport).to have_been_requested.once
  end

  context 'with fulfillment webhooks' do
    let(:client) { instance_double(ShopifyAPI::Clients::Graphql::Admin) }

    before do
      order_response = instance_double(ShopifyAPI::Clients::HttpResponse, body: {
                                         'data' => { 'order' => { 'id' => 'gid://shopify/Order/901', 'name' => '#1001',
                                                                  'customer' => { 'id' => 'gid://shopify/Customer/194' } } }
                                       })
      allow(Shopify::ApiContext).to receive(:admin_client).with(hook: hook).and_return(client)
      allow(client).to receive(:query).and_return(order_response)
    end

    it 'sends shipping and delivery once each, resolving the customer from the parent order' do
      receive_webhook(fulfillment, 'fulfillments/create')
      receive_webhook(fulfillment, 'fulfillments/update')
      receive_webhook(fulfillment.merge('shipment_status' => 'delivered'), 'fulfillments/update')

      expect(Shopify::NoticeDelivery.pluck(:status)).to eq(%w[sent sent])
      expect(Shopify::NoticeDelivery.order(:id).map { |delivery| delivery.message.content })
        .to eq(['Order #1001: in_transit', 'Order #1001: delivered'])
      expect(transport).to have_been_requested.twice
    end

    it 'does not query protected order data when notices are disabled' do
      setting.update!(enabled: false)
      expect(client).not_to receive(:query)

      receive_webhook(fulfillment, 'fulfillments/update')

      expect(ShopifyWebhookReceipt.last.outcome).to eq('omitted_disabled')
      expect(transport).not_to have_been_requested
    end

    it 'does not retry a lookup for an expired event' do
      expect(client).not_to receive(:query)

      receive_webhook(fulfillment, 'fulfillments/update', occurred_at: 25.hours.ago)

      expect(ShopifyWebhookReceipt.last.outcome).to eq('omitted_expired')
    end

    it 'finishes with a controlled outcome after five failed parent order lookups' do
      allow(client).to receive(:query).and_raise(Net::ReadTimeout)

      receive_webhook(fulfillment, 'fulfillments/update')
      4.times { perform_enqueued_jobs(only: Shopify::WebhookProcessingJob) }

      expect(client).to have_received(:query).exactly(5).times
      expect(ShopifyWebhookReceipt.last).to have_attributes(outcome: 'omitted_order_lookup_failed', processed_at: be_present, payload: nil)
      expect(enqueued_jobs.none? { |job| job[:job] == Shopify::WebhookProcessingJob }).to be(true)
      expect(transport).not_to have_been_requested
    end
  end

  it 'records missing consent without sending' do
    consent.update!(granted: false)
    receive_webhook(order)

    expect(Shopify::NoticeDelivery.last).to have_attributes(status: 'skipped', reason: 'no_consent', data: nil)
    expect(transport).not_to have_been_requested
  end

  it 'records a missing phone without sending' do
    contact.update!(phone_number: nil)
    receive_webhook(order)

    expect(Shopify::NoticeDelivery.last).to have_attributes(status: 'skipped', reason: 'invalid_phone', data: nil)
    expect(transport).not_to have_been_requested
  end

  it 'records an unapproved template without sending' do
    channel.update!(message_templates: [template.merge('status' => 'REJECTED')])
    receive_webhook(order)

    expect(Shopify::NoticeDelivery.last).to have_attributes(status: 'skipped', reason: 'template_unavailable')
    expect(transport).not_to have_been_requested
  end

  it 'records a missing WhatsApp inbox without sending' do
    setting.update!(inbox: nil)
    receive_webhook(order)

    expect(Shopify::NoticeDelivery.last).to have_attributes(status: 'skipped', reason: 'template_unavailable')
    expect(transport).not_to have_been_requested
  end

  it 'records provider rejection without sending again' do
    stub_request(:post, provider_url).to_return(status: 400, body: { error: { code: 132_001, message: 'Template unavailable' } }.to_json,
                                                headers: { 'Content-Type' => 'application/json' })
    receive_webhook(order)
    delivery = Shopify::NoticeDelivery.last
    SendReplyJob.perform_now(delivery.message_id)

    expect(delivery.reload).to have_attributes(status: 'failed', reason: 'provider_rejected')
    expect(delivery.message).to be_failed
    expect(transport).to have_been_requested.once
  end

  it 'does not resend an uncertain provider outcome' do
    stub_request(:post, provider_url).to_timeout
    expect { receive_webhook(order) }.to raise_error(Net::OpenTimeout)
    delivery = Shopify::NoticeDelivery.last
    SendReplyJob.perform_now(delivery.message_id)

    expect(delivery.reload).to have_attributes(status: 'uncertain', reason: 'provider_outcome_unknown')
    expect(transport).to have_been_requested.once
  end

  it 'stops a prepared message after a signed uninstallation' do
    receive_webhook(order, send_messages: false)
    delivery = Shopify::NoticeDelivery.last
    expect(delivery.status).to eq('prepared')
    receive_webhook({}, 'app/uninstalled')
    SendReplyJob.perform_now(delivery.message_id)
    receive_webhook(order.merge('id' => 903))

    expect(hook.reload).to be_disabled
    expect(delivery.reload).to have_attributes(status: 'skipped', reason: 'inactive_installation')
    expect(ShopifyWebhookReceipt.last.outcome).to eq('omitted_inactive_installation')
    expect(transport).not_to have_been_requested
  end

  it 'rechecks consent when sending an already prepared message' do
    receive_webhook(order, send_messages: false)
    consent.update!(granted: false)
    delivery = Shopify::NoticeDelivery.last
    SendReplyJob.perform_now(delivery.message_id)

    expect(delivery.reload).to have_attributes(status: 'skipped', reason: 'no_consent')
    expect(delivery.message).to be_failed
    expect(transport).not_to have_been_requested
  end

  it 'rechecks template approval when sending an already prepared message' do
    receive_webhook(order, send_messages: false)
    channel.update!(message_templates: [template.merge('status' => 'REJECTED')])
    delivery = Shopify::NoticeDelivery.last
    SendReplyJob.perform_now(delivery.message_id)

    expect(delivery.reload).to have_attributes(status: 'skipped', reason: 'template_unavailable')
    expect(delivery.message).to be_failed
    expect(transport).not_to have_been_requested
  end
end
