require 'rails_helper'

RSpec.describe 'External notice settings', type: :request do
  let(:account) { create(:account).tap { |record| record.enable_features!('calendar_integration') } }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:resource) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let(:path) { "/api/v1/accounts/#{account.id}/integrations/calendar_resources/#{resource.id}/external_notices" }

  it 'explains paid templates and exposes drafts without enabling or submitting anything' do
    get path, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['settings']['external_notices_enabled']).to be(false)
    expect(response.parsed_body['drafts'].size).to eq(3)
    expect(response.parsed_body['drafts'].pluck('status')).to eq(%w[NOT_SUBMITTED NOT_SUBMITTED NOT_SUBMITTED])
    expect(response.parsed_body['settings']['external_daily_agenda_minute']).to eq(420)
    expect(response.parsed_body['cost_notice']).to be_present
    expect(WebMock).not_to have_requested(:post, /graph.facebook.com/)
  end

  it 'saves the daily time in local minutes without enabling notices' do
    patch path, params: { external_daily_agenda_minute: 465 }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(resource.reload).to have_attributes(external_daily_agenda_minute: 465, external_notices_enabled: false)
  end

  [-1, 1440, '07:00', 420.5, nil].each do |value|
    it "rejects an invalid daily time #{value.inspect}" do
      patch path, params: { external_daily_agenda_minute: value }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(resource.reload.external_daily_agenda_minute).to eq(420)
    end
  end

  it 'lists only this accounts Cloud inboxes and reports exact template approval' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    definition = Calendar::ExternalNotices::Templates.definition('booking', account).deep_stringify_keys.merge('status' => 'APPROVED')
    channel.update!(message_templates: [definition])
    resource.update!(external_inbox: channel.inbox)
    get path, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['inboxes'].pluck('id')).to eq([channel.inbox.id])
    expect(response.parsed_body['drafts'].first['status']).to eq('APPROVED')
    definition['components'].first['text'] = 'different'
    channel.update!(message_templates: [definition])
    get path, headers: admin.create_new_auth_token
    expect(response.parsed_body['drafts'].first['status']).to eq('DIFFERENT')
  end

  it 'rejects strings pretending to be booleans' do
    patch path, params: { external_notices_enabled: 'false' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(resource.reload.external_notices_enabled?).to be(false)
  end

  it 'requires a usable destination before enabling' do
    patch path, params: { external_notices_enabled: true }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not expose settings or prepared messages to an agent' do
    get path, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not allow another accounts administrator to change settings' do
    other = create(:user, account: create(:account), role: :administrator)
    patch path, params: { external_paid_templates: true }, headers: other.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(resource.reload.external_paid_templates?).to be(false)
  end

  it 'allows an administrator to test before activating without booking or contacting providers' do
    post "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews", headers: admin.create_new_auth_token,
                                                                             params: { from: '2030-01-15', to: '2030-01-16' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('simulation' => true, 'question' => 'service')
    expect(account.calendar_events).to be_empty
    expect(WebMock).not_to have_requested(:post, /graph.facebook.com|googleapis.com|api.openai.com/)
  end

  it 'rejects agents and unknown operations in the preview' do
    preview_path = "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews"
    post preview_path, headers: agent.create_new_auth_token, params: { from: '2030-01-15', to: '2030-01-16' }, as: :json
    expect(response).to have_http_status(:unauthorized)
    post preview_path, headers: admin.create_new_auth_token, params: { operation: 'send', calendar_event_id: 1 }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects an excessive preview range before accessing appointments or Google' do
    preview_path = "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews"
    input = { from: '2030-01-01', to: '2031-01-01', operation: 'reschedule', calendar_event_id: 1 }
    post preview_path, headers: admin.create_new_auth_token, params: input, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(WebMock).not_to have_requested(:get, /googleapis.com/)
  end

  context 'without the calendar feature' do
    before { account.disable_features!('calendar_integration') }

    it 'neither shows nor changes notices and does not run the preview' do
      get path, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:forbidden)
      patch path, params: { external_notices_enabled: true }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(resource.reload.external_notices_enabled?).to be(false)
      post "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews", headers: admin.create_new_auth_token,
                                                                               params: { from: '2030-01-15', to: '2030-01-16' }, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  context 'with a calendar for the preview' do
    let(:preview_path) { "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews" }
    let(:params) { { calendar_id: calendar.id, from: '2030-01-15', to: '2030-01-16' } }

    before do
      service = account.calendar_services.create!(name: 'Consulta', duration_minutes: 30)
      service.calendar_service_resources.create!(account: account, calendar_resource: resource)
      connection.update!(access_token: 'local', access_token_expires_at: 2.hours.from_now)
      client = instance_double(Integrations::GoogleCalendar::Client, free_busy: { 'doctor' => [] }, list_events: [])
      allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    end

    it 'tests only this calendar' do
      post preview_path, headers: admin.create_new_auth_token, params: params, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('simulation' => true)
      expect(response.parsed_body['selection']).to include('calendar_service_id' => account.calendar_services.first.id)
    end

    it 'does not test a calendar whose AI or use is off' do
      calendar.update!(ai_enabled: false)
      post preview_path, headers: admin.create_new_auth_token, params: params, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      calendar.update!(ai_enabled: true, is_enabled: false)
      post preview_path, headers: admin.create_new_auth_token, params: params, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'does not reach a calendar of another account' do
      other = create(:account)
      foreign = create(:calendar_connection, account: other).connection_calendars.create!(account: other, external_id: 'x', is_enabled: true)
      post preview_path, headers: admin.create_new_auth_token, params: params.merge(calendar_id: foreign.id), as: :json
      expect(response).to have_http_status(:not_found)
    end
  end
end
