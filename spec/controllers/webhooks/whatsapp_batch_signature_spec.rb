require 'rails_helper'

RSpec.describe 'WhatsApp batch signatures with unresolved destinations', type: :request do
  let(:secret) { 'motor-d-app-secret' }
  let(:channel) do
    create(:channel_whatsapp, provider: 'whatsapp_cloud', phone_number: '+593990001001', sync_templates: false, validate_provider_config: false,
                              provider_config: { api_key: 'local-only', phone_number_id: '123450000000001',
                                                 source: 'manual_setup_v2', app_secret: secret })
  end
  let(:known_change) do
    { field: 'messages', value: {
      messaging_product: 'whatsapp',
      metadata: { display_phone_number: channel.phone_number.delete_prefix('+'), phone_number_id: '123450000000001' },
      contacts: [{ wa_id: '593999123456', profile: { name: 'Motor D local contact' } }],
      messages: [{ id: 'wamid.motor-d-known', from: '593999123456', timestamp: Time.current.to_i.to_s,
                   type: 'text', text: { body: 'Known phone' } }]
    } }
  end

  before do
    InstallationConfig.where(name: 'WHATSAPP_APP_SECRET').delete_all
    GlobalConfig.clear_cache
    allow(Webhooks::WhatsappEventsJob).to receive(:perform_later)
  end

  it 'accepts a channel-signed callback containing a known phone and a phone not connected to this installation' do
    unknown = known_change.deep_dup
    unknown[:value][:metadata] = { display_phone_number: '593999000001', phone_number_id: '123450000000002' }
    unknown[:value][:messages].first[:id] = 'wamid.motor-d-unknown'
    body = { object: 'whatsapp_business_account', entry: [{ id: '123450000000010', changes: [known_change, unknown] }] }.to_json
    signature = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, body)}"

    with_modified_env WHATSAPP_APP_SECRET: nil do
      post "/webhooks/whatsapp/#{channel.phone_number}", params: body,
                                                         headers: { 'CONTENT_TYPE' => 'application/json', 'X-Hub-Signature-256' => signature }
    end

    expect(response).to have_http_status(:ok)
    expect(Webhooks::WhatsappEventsJob).to have_received(:perform_later).once
  end

  it 'accepts a channel-signed callback mixing messages and a template status without phone metadata' do
    template = { field: 'message_template_status_update', value: {
      event: 'APPROVED', message_template_id: '123450000000011', message_template_name: 'motor_d_local', message_template_language: 'es'
    } }
    body = { object: 'whatsapp_business_account', entry: [{ id: '123450000000010', changes: [known_change, template] }] }.to_json
    signature = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, body)}"

    with_modified_env WHATSAPP_APP_SECRET: nil do
      post "/webhooks/whatsapp/#{channel.phone_number}", params: body,
                                                         headers: { 'CONTENT_TYPE' => 'application/json', 'X-Hub-Signature-256' => signature }
    end

    expect(response).to have_http_status(:ok)
    expect(Webhooks::WhatsappEventsJob).to have_received(:perform_later).once
  end
end
