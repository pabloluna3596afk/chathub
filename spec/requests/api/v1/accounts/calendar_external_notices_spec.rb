require 'rails_helper'

RSpec.describe 'External notice settings', type: :request do
  let(:account) { create(:account) }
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
    expect(response.parsed_body['cost_notice']).to be_present
    expect(WebMock).not_to have_requested(:post, /graph.facebook.com/)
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
    post "/api/v1/accounts/#{account.id}/integrations/calendar_ai_previews", headers: admin.create_new_auth_token,
                                                                        params: { from: '2030-01-01', to: '2031-01-01', operation: 'reschedule',
                                                                                  calendar_event_id: 1 }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(WebMock).not_to have_requested(:get, /googleapis.com/)
  end
end
