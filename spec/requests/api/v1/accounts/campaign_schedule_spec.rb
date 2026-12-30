require 'rails_helper'

RSpec.describe 'Campaign scheduling', type: :request do
  let(:account) { create(:account, locale: 'es') }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:headers) { administrator.create_new_auth_token }
  let(:label) { create(:label, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/campaigns" }

  before { travel_to Time.utc(2026, 12, 27, 15) }

  [:channel_sms, :channel_twilio_sms, :channel_whatsapp].each do |factory|
    context "with #{factory}" do
      let(:channel) do
        if factory == :channel_whatsapp
          create(factory, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
        else
          create(factory, account: account)
        end
      end
      let(:inbox) { create(:inbox, channel: channel, account: account) }
      let(:attributes) do
        { inbox_id: inbox.id, title: 'Schedule', message: 'Hello', audience: [{ type: 'Label', id: label.id }] }
      end

      it 'rejects a past schedule and an explicit empty schedule with a translated 422' do
        [6.minutes.ago.iso8601, nil, 'invalid'].each do |date|
          post url, params: attributes.merge(scheduled_at: date), headers: headers, as: :json
          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.to_s).to include('cinco minutos')
        end
      end

      it 'accepts the five-minute clock tolerance and an explicit future offset' do
        [5.minutes.ago.iso8601, '2026-12-30T10:00:00-05:00'].each do |date|
          post url, params: attributes.merge(scheduled_at: date), headers: headers, as: :json
          expect(response).to have_http_status(:success)
          expect(response.parsed_body['scheduled_at']).to eq(Time.iso8601(date).to_i)
        end
      end

      it 'preserves the documented immediate API contract when the field is omitted' do
        post url, params: attributes, headers: headers, as: :json
        expect(response).to have_http_status(:success)
        expect(response.parsed_body['scheduled_at']).to eq(Time.current.to_i)
      end

      it 'allows drafts with a past or empty date' do
        [nil, 1.day.ago.iso8601].each do |date|
          post url, params: attributes.merge(campaign_status: 'draft', scheduled_at: date), headers: headers, as: :json
          expect(response).to have_http_status(:success)
          expect(response.parsed_body['campaign_status']).to eq('draft')
        end
      end

      it 'rejects rescheduling and activation of a saved draft with a past date' do
        campaign = create(:campaign, account: account, inbox: inbox, scheduled_at: 1.day.ago)
        patch "#{url}/#{campaign.display_id}", params: { scheduled_at: 10.minutes.ago.iso8601 }, headers: headers, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
        campaign.update!(campaign_status: 'draft')
        patch "#{url}/#{campaign.display_id}", params: { campaign_status: 'active' }, headers: headers, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it 'allows metadata edits of an overdue campaign and its scheduler transition' do
        campaign = create(:campaign, account: account, inbox: inbox, scheduled_at: 1.day.ago)
        patch "#{url}/#{campaign.display_id}", params: { title: 'Renamed' }, headers: headers, as: :json
        expect(response).to have_http_status(:success)
        expect(campaign.reload.update(campaign_status: 'processing')).to be(true)
      end
    end
  end

  it 'returns an English validation error for an English account' do
    account.update!(locale: 'en')
    inbox = create(:inbox, account: account, channel: create(:channel_sms, account: account))
    post url, params: { title: 'Schedule', message: 'Hello', inbox_id: inbox.id, scheduled_at: 1.day.ago.iso8601 },
              headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.to_s).to include('five minutes')
  end

  it 'keeps website campaigns automatic even with a past supplied date' do
    inbox = create(:inbox, account: account)
    post url, params: { inbox_id: inbox.id, title: 'Web', message: 'Hello', scheduled_at: 1.day.ago.iso8601,
                        trigger_rules: { url: 'https://example.com' } }, headers: headers, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['scheduled_at']).to be_nil
  end

  it 'exports CSV and XLSX dates in the account zone and language' do
    account.update!(reporting_timezone: 'America/Guayaquil')
    account.enable_features!('customer_data_export')
    campaign = create(:campaign, account: account)
    create(:campaign_recipient, account: account, campaign: campaign, inbox: campaign.inbox,
                                sent_at: Time.utc(2026, 12, 30, 15), delivered_at: Time.utc(2027, 1, 7, 15))
    get "#{url}/#{campaign.display_id}/export_recipients", headers: headers
    expect(response).to have_http_status(:success)
    csv = CSV.parse(response.body.force_encoding('UTF-8').delete_prefix("\xEF\xBB\xBF"), headers: true)
    expect(csv.first['sent_at']).to eq('30 dic, 10:00')
    expect(csv.first['delivered_at']).to eq('7 ene 2027, 10:00')
    get "#{url}/#{campaign.display_id}/export_recipients", params: { export_format: 'xlsx' }, headers: headers
    expect(response).to have_http_status(:success)
    expect(xlsx_xml(response.body)[:all]).to include('30 dic, 10:00', '7 ene 2027, 10:00')
  end
end
