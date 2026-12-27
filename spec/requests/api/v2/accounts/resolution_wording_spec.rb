require 'rails_helper'

RSpec.describe 'Report CSV resolution wording', type: :request do
  let(:account) { create(:account, locale: 'es', settings: { 'resolved_label_key' => 'sold' }) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:period) { { since: 1.day.ago.to_i.to_s, until: Time.current.to_i.to_s, timezone_offset: 0, export_format: 'csv' } }

  before { account.enable_features!('report_export') }

  %w[agents inboxes labels teams conversations_summary].each do |report|
    it "uses the normal Spanish count heading in #{report}" do
      get "/api/v2/accounts/#{account.id}/reports/#{report}.csv", params: period, headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Número de resoluciones')
      expect(response.body).not_to include('vendidas')
    end
  end
end
