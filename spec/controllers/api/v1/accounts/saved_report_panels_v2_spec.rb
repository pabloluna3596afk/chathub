require 'rails_helper'

RSpec.describe 'Saved report panels v2 lifecycle', type: :request do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:headers) { admin.create_new_auth_token }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels" }
  let(:definition) do
    { schema_version: 2, timezone: 'America/Guayaquil', name: 'Support', date_preset: 'last_30_days', filters: [],
      widgets: [{ id: 'count', type: 'metric', source: 'preset', metric: 'conversations_count', filter_scope: 'panel',
                  date_basis: 'conversation_created' }] }
  end

  it 'creates a versioned panel, exposes unwrapped cards and blocks an old reader from calculating them' do
    post path, params: { saved_report_panel: definition }, headers: headers, as: :json
    expect(response).to have_http_status(:success)
    record = account.saved_report_panels.last
    expect(record[:widgets]).to include('__panel_schema' => 2)
    expect(response.parsed_body).to include('schema_version' => 2, 'timezone' => 'America/Guayaquil', 'lock_version' => 0)
    expect(response.parsed_body['widgets'].first['id']).to eq('count')
    old_reader = record.dup
    allow(old_reader).to receive(:widgets).and_return(record[:widgets])
    expect { Reports::PanelRunnerService.new(panel: old_reader, account: account, user: admin).perform }.to raise_error(NoMethodError)
  end

  it 'uses identical temporary context in run and XLSX and does not save it' do
    account.enable_features!('report_export')
    post path, params: { saved_report_panel: definition }, headers: headers, as: :json
    record = account.saved_report_panels.last
    create(:conversation, account: account, inbox: inbox)
    overrides = { filters: [
      { operation: 'set', attribute_key: 'inbox_id', custom_attribute_type: '', filter_operator: 'equal_to', values: [inbox.id] }
    ] }
    post "#{path}/#{record.id}/run", params: { overrides: overrides }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['widgets'].first).to include('state' => 'ready', 'value' => 1)
    post "#{path}/#{record.id}/export", params: { overrides: overrides }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(xlsx_xml(response.body)[:all]).to include('America/Guayaquil', 'Cambios temporales', inbox.name)
    expect(record.reload.filters).to eq([])
  end

  it 'rejects concurrent updates before overwriting a definition' do
    post path, params: { saved_report_panel: definition }, headers: headers, as: :json
    record = account.saved_report_panels.last
    patch "#{path}/#{record.id}", params: { saved_report_panel: { name: 'First' }, expected_lock_version: 0 }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    patch "#{path}/#{record.id}", params: { saved_report_panel: { name: 'Stale' }, expected_lock_version: 0 }, headers: headers, as: :json
    expect(response).to have_http_status(:conflict)
    expect(record.reload.name).to eq('First')
  end

  it 'previews legacy conversion without writing, saves explicitly and can restore the exact legacy logic' do
    widget = { id: 'old', type: 'metric', metric: 'conversations_count', scope_type: 'inbox', scope_id: inbox.id }
    legacy = create(:saved_report_panel, account: account, created_by: admin, favorite: true, widgets: [widget])
    before = legacy.panel_definition.deep_dup
    expect do
      post "#{path}/#{legacy.id}/conversion_preview", headers: headers, as: :json
    end.not_to(change { legacy.reload.attributes })
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['errors']).to eq([])
    candidate = response.parsed_body['definition']
    expect(candidate['widgets'].first).to include('filter_scope' => 'custom', 'filters' => [include('attribute_key' => 'inbox_id')])
    patch "#{path}/#{legacy.id}", params: { saved_report_panel: candidate, expected_lock_version: legacy.lock_version }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(legacy.reload.legacy_definition).to eq(before)
    legacy.restore_legacy_definition!
    expect(legacy.reload.panel_definition).to eq(before.merge('favorite' => true))
  end

  it 'blocks an ambiguous OR conversion and preserves its original JSON' do
    filters = [{ 'attribute_key' => 'status', 'filter_operator' => 'equal_to', 'values' => ['open'], 'query_operator' => 'OR' }]
    legacy = create(:saved_report_panel, account: account, created_by: admin, filters: filters)
    post "#{path}/#{legacy.id}/conversion_preview", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['errors']).not_to be_empty
    expect(legacy.reload.filters).to eq(filters)
  end
end
