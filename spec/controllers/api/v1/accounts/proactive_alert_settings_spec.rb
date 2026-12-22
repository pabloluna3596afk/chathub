require 'rails_helper'

RSpec.describe 'Proactive alert settings', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  it 'returns disabled defaults without writing settings' do
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('settings', 'proactive_alerts')).to eq(AccountProactiveAlerts::DEFAULTS)
    expect(account.reload.settings).not_to have_key('proactive_alerts')
  end

  it 'accepts typed partial updates without losing the rest of the configuration' do
    account.update!(settings: { 'proactive_alerts' => { 'end_hour' => 24 } })

    patch "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token,
                                            params: { proactive_alerts: { enabled: true, start_hour: 20, working_days: [1, 3] } }, as: :json

    expect(response).to have_http_status(:ok)
    expect(account.reload.proactive_alert_settings).to include('enabled' => true, 'start_hour' => 20, 'end_hour' => 24, 'working_days' => [1, 3])
  end

  [nil, 'yes', [], { enabled: 'true' }, { escalate: 1 }, { unanswered_hours: '2' }, { unanswered_hours: 0 },
   { unanswered_hours: 49 }, { whatsapp_window_minutes: 0 }, { whatsapp_window_minutes: 241 }, { start_hour: 2.5 },
   { start_hour: 20 }, { end_hour: 0 }, { end_hour: 25 }, { working_days: [] }, { working_days: ['1'] },
   { working_days: [1, 1] }, { working_days: [7] }, { unknown: true }].each do |value|
    it "rejects invalid settings #{value.inspect} at the request boundary" do
      patch "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, params: { proactive_alerts: value }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.reload.settings).not_to have_key('proactive_alerts')
    end
  end

  it 'rejects non-administrators and another account' do
    agent = create(:user, account: account, role: :agent)
    other_account = create(:account)

    patch "/api/v1/accounts/#{account.id}", headers: agent.create_new_auth_token, params: { proactive_alerts: { enabled: true } }, as: :json
    expect(response).to have_http_status(:unauthorized)
    patch "/api/v1/accounts/#{other_account.id}", headers: admin.create_new_auth_token, params: { proactive_alerts: { enabled: true } }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(account.reload.settings).not_to have_key('proactive_alerts')
    expect(other_account.reload.settings).not_to have_key('proactive_alerts')
  end
end
