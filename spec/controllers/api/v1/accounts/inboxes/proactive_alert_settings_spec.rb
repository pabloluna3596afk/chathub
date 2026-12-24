require 'rails_helper'

RSpec.describe 'Inbox proactive alert settings', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }

  it 'returns disabled defaults without writing settings or exposing a WhatsApp option on other channels' do
    get "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['proactive_alerts']).to eq(InboxProactiveAlerts::DEFAULTS)
    expect(inbox.reload.proactive_alerts).to eq({})
  end

  it 'updates one inbox and preserves thresholds on a partial disable' do
    other = create(:inbox, account: account)
    inbox.update!(proactive_alerts: { enabled: true, unanswered_minutes: 30, escalate: false })

    patch "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}", headers: admin.create_new_auth_token,
                                                                params: { proactive_alerts: { enabled: false } }, as: :json

    expect(response).to have_http_status(:ok)
    expect(inbox.reload.proactive_alert_settings).to eq('enabled' => false, 'unanswered_minutes' => 30, 'escalate' => false)
    expect(other.reload.proactive_alerts).to eq({})
  end

  [nil, 'yes', [], { enabled: 'true' }, { escalate: 1 }, { unanswered_minutes: '120' }, { unanswered_minutes: 0 },
   { unanswered_minutes: 45 }, { unanswered_minutes: 300 }, { unanswered_minutes: 2.5 }, { unanswered_hours: 2 },
   { start_hour: 9 }, { working_days: [1] }, { unknown: true }].each do |value|
    it "rejects invalid settings #{value.inspect} at the request boundary" do
      patch "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}", headers: admin.create_new_auth_token,
                                                                  params: { proactive_alerts: value }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(inbox.reload.proactive_alerts).to eq({})
    end
  end

  it 'rejects a WhatsApp window setting on an email inbox' do
    email_inbox = create(:channel_email, account: account).inbox
    patch "/api/v1/accounts/#{account.id}/inboxes/#{email_inbox.id}", headers: admin.create_new_auth_token,
                                                                      params: { proactive_alerts: { whatsapp_window_minutes: 120 } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(email_inbox.reload.proactive_alerts).to eq({})
  end

  it 'accepts the WhatsApp window on a Twilio WhatsApp inbox' do
    whatsapp = create(:channel_twilio_sms, account: account, medium: 'whatsapp').inbox
    patch "/api/v1/accounts/#{account.id}/inboxes/#{whatsapp.id}",
          headers: admin.create_new_auth_token,
          params: { proactive_alerts: { enabled: true, whatsapp_window_minutes: 240 } }, as: :json
    expect(response).to have_http_status(:ok)
    expect(whatsapp.reload.proactive_alert_settings['whatsapp_window_minutes']).to eq(240)
  end

  it 'rejects unlisted WhatsApp thresholds' do
    whatsapp = create(:channel_twilio_sms, account: account, medium: 'whatsapp').inbox
    patch "/api/v1/accounts/#{account.id}/inboxes/#{whatsapp.id}", headers: admin.create_new_auth_token,
                                                                   params: { proactive_alerts: { whatsapp_window_minutes: 30 } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'validates the JSON shape before creating an inbox' do
    expect do
      post "/api/v1/accounts/#{account.id}/inboxes", headers: admin.create_new_auth_token,
                                                     params: { name: 'Reception', channel: { type: 'api' }, proactive_alerts: [] }, as: :json
    end.not_to change(Inbox, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects an agent and a user from another account' do
    agent = create(:user, account: account, role: :agent)
    foreign = create(:inbox)
    patch "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}", headers: agent.create_new_auth_token,
                                                                params: { proactive_alerts: { enabled: true } }, as: :json
    expect(response).to have_http_status(:unauthorized)
    patch "/api/v1/accounts/#{account.id}/inboxes/#{foreign.id}", headers: admin.create_new_auth_token,
                                                                  params: { proactive_alerts: { enabled: true } }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(inbox.reload.proactive_alerts).to eq({})
    expect(foreign.reload.proactive_alerts).to eq({})
  end

  it 'hides legacy account settings and refuses the removed account-level update' do
    account.update!(settings: { proactive_alerts: { enabled: true, start_hour: 9 } })
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['settings']).not_to have_key('proactive_alerts')

    patch "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token,
                                            params: { proactive_alerts: { enabled: true } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to be_present
    expect(inbox.proactive_alert_settings['enabled']).to be(false)
  end
end
