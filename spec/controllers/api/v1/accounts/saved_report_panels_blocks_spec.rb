require 'rails_helper'

RSpec.describe 'Saved report panels with blocks', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { admin.create_new_auth_token }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels" }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin) }
  let(:definition) { build(:saved_report_panel, account: account, created_by: admin).panel_definition }

  it 'creates, lists and reads a panel with its block configuration' do
    post path, headers: headers, params: { saved_report_panel: definition }, as: :json
    expect(response).to have_http_status(:ok)
    id = response.parsed_body.fetch('id')
    get path, headers: headers
    expect(response.parsed_body.map { |item| item.fetch('id') }).to include(id)
    get "#{path}/#{id}", headers: headers
    expect(response.parsed_body.fetch('widgets').sole).to include('type' => 'block')
  end

  it 'saves, edits and deletes calculation definitions through the account API' do
    calculation = { 'id' => 'ratio', 'name' => 'Resueltas / Total', 'scope' => 'metric',
                    'expression' => { 'operator' => 'divide', 'left' => { 'metric' => 'resolved_count' },
                                      'right' => { 'metric' => 'conversations_count' } } }
    definition['calculations'] = [calculation]
    post path, headers: headers, params: { saved_report_panel: definition }, as: :json
    expect(response).to have_http_status(:ok)
    result = response.parsed_body
    expect(result.fetch('calculations')).to eq([calculation])
    calculation['name'] = 'Proporción resuelta'
    patch "#{path}/#{result['id']}", headers: headers,
                                     params: { saved_report_panel: { calculations: [calculation] }, expected_lock_version: result['lock_version'] },
                                     as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch('calculations').sole.fetch('name')).to eq('Proporción resuelta')
    patch "#{path}/#{result['id']}", headers: headers,
                                     params: { saved_report_panel: { calculations: [] },
                                               expected_lock_version: response.parsed_body['lock_version'] }, as: :json
    expect(response).to have_http_status(:ok)
    expect(SavedReportPanel.find(result['id']).calculations).to be_empty
  end

  it 'rejects foreign calculation operands and denies formula previews to agents' do
    foreign = create(:custom_attribute_definition, attribute_display_type: 'number')
    definition['calculations'] = [{ 'id' => 'foreign', 'name' => 'Otro campo', 'scope' => 'record',
                                    'expression' => { 'operator' => 'add', 'left' => { 'attribute_id' => foreign.id.to_s },
                                                      'right' => { 'value' => 1 } } }]
    post "#{path}/preview", headers: headers, params: { saved_report_panel: definition }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.fetch('errors')).to include(hash_including('code' => 'incompatible_type'))
    post "#{path}/preview", headers: agent.create_new_auth_token, params: { saved_report_panel: definition }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'requires the current lock version for updates and preserves existing blocks' do
    patch "#{path}/#{panel.id}", headers: headers, params: { saved_report_panel: { favorite: true } }, as: :json
    expect(response).to have_http_status(:conflict)
    patch "#{path}/#{panel.id}", headers: headers,
                                 params: { saved_report_panel: { favorite: true }, expected_lock_version: panel.lock_version }, as: :json
    expect(response).to have_http_status(:ok)
    expect(panel.reload).to be_favorite
    expect(panel.widgets.sole.fetch('type')).to eq('block')
  end

  %w[metric chart table].each do |type|
    it "rejects #{type} in create, update and preview requests" do
      panel
      definition['widgets'].first['type'] = type
      post path, headers: headers, params: { saved_report_panel: definition }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      patch "#{path}/#{panel.id}", headers: headers,
                                   params: { saved_report_panel: definition, expected_lock_version: panel.lock_version }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      post "#{path}/preview", headers: headers, params: { saved_report_panel: definition }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(panel.reload.widgets.sole.fetch('type')).to eq('block')
    end
  end

  it 'rejects v1 and unversioned definitions' do
    [definition.except('schema_version'), definition.merge('schema_version' => 1)].each do |invalid|
      post path, headers: headers, params: { saved_report_panel: invalid }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'executes saved and preview blocks through the block reader' do
    post "#{path}/#{panel.id}/run", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch('widgets').sole).to include('type' => 'block', 'value' => 0)
    post "#{path}/preview", headers: headers, params: { saved_report_panel: definition }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch('widgets').sole).to include('type' => 'block', 'value' => 0)
  end

  it 'keeps panel data inaccessible to agents and other accounts' do
    foreign = create(:saved_report_panel)
    get path, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq([])
    get "#{path}/#{foreign.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end

  it 'deletes the panel and its embedded block data without deleting account data' do
    id = panel.id
    delete "#{path}/#{id}", headers: headers
    expect(response).to have_http_status(:no_content)
    expect(SavedReportPanel.exists?(id)).to be(false)
    expect(Account.exists?(account.id)).to be(true)
  end
end
