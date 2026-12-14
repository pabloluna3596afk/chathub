require 'rails_helper'

RSpec.describe 'Saved report panel definition boundary', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin) }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels" }
  let(:definition) do
    { schema_version: 2, timezone: 'UTC', name: 'Support', date_preset: 'last_7_days', filters: [],
      widgets: [{ id: 'count', type: 'metric', metric: 'conversations_count', filter_scope: 'panel', date_basis: 'conversation_created' }] }
  end

  %w[create preview update].each do |action|
    it "validates #{action} before accepting a versioned definition and does not activate it" do
      definition[:filters] = false
      params = { saved_report_panel: definition }
      if action == 'update'
        patch "#{path}/#{panel.id}", params: params, headers: admin.create_new_auth_token, as: :json
      else
        post "#{path}#{action == 'preview' ? '/preview' : ''}", params: params, headers: admin.create_new_auth_token, as: :json
      end
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include('code' => 'invalid_panel_definition')
      expect(response.parsed_body['errors']).to include('path' => 'filters', 'code' => 'invalid_shape')
    end
  end

  it 'previews valid v2 without persisting a panel' do
    expect do
      post "#{path}/preview", params: { saved_report_panel: definition }, headers: admin.create_new_auth_token, as: :json
    end.not_to change(SavedReportPanel, :count)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['widgets'].first).to include('state' => 'ready', 'value' => 0)
  end

  it 'validates all preview filters instead of silently accepting eleven' do
    definition.delete(:schema_version)
    definition.delete(:timezone)
    definition[:filters] = Array.new(11) { { attribute_key: 'status', filter_operator: 'equal_to', values: ['open'] } }
    post "#{path}/preview", params: { saved_report_panel: definition }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  [nil, {}, ['invalid'], 'invalid'].each do |filters|
    it "rejects malformed filter containers #{filters.inspect} without normalizing them to empty" do
      post "#{path}/preview", params: { saved_report_panel: { filters: filters, widgets: panel.widgets } },
                              headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'preserves omitted fields on an existing panel PATCH' do
    before = panel.attributes.slice('filters', 'widgets', 'date_preset', 'business_hours')
    patch "#{path}/#{panel.id}", params: { saved_report_panel: { name: 'Renamed' } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(panel.reload.attributes.slice(*before.keys)).to eq(before)
  end

  it 'allows renaming a legacy panel without imposing the new execution range contract' do
    panel.update!(date_preset: 'custom', custom_since: 0, custom_until: 1000.days.to_i)
    before = panel.attributes.slice('filters', 'widgets', 'date_preset', 'custom_since', 'custom_until')
    patch "#{path}/#{panel.id}", params: { saved_report_panel: { name: 'Renamed' } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(panel.reload.attributes.slice(*before.keys)).to eq(before)
  end
end
