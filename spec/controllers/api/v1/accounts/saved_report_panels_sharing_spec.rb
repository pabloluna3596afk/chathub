require 'rails_helper'

RSpec.describe 'Shared report panels', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels" }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin) }

  it 'lists only readable panels and denies direct access to private panels' do
    panel
    get path, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq([])
    get "#{path}/#{panel.id}", headers: headers
    expect(response).to have_http_status(:forbidden)
    post "#{path}/#{panel.id}/run", headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'allows reading and running shared panels but never editing or previewing arbitrary definitions' do
    panel.update!(sharing: { 'mode' => 'account' })
    get "#{path}/#{panel.id}", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['can_edit']).to be(false)
    post "#{path}/#{panel.id}/run", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    patch "#{path}/#{panel.id}", headers: headers,
                                 params: { saved_report_panel: { name: 'Changed' }, expected_lock_version: panel.lock_version }, as: :json
    expect(response).to have_http_status(:forbidden)
    delete "#{path}/#{panel.id}", headers: headers
    expect(response).to have_http_status(:forbidden)
    post "#{path}/preview", headers: headers, params: { saved_report_panel: panel.panel_definition }, as: :json
    expect(response).to have_http_status(:forbidden)
    post path, headers: headers, params: { saved_report_panel: panel.panel_definition }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'revokes single-widget execution on the next request' do
    panel.update!(sharing: { 'mode' => 'agents', 'agent_ids' => [agent.id] })
    post "#{path}/#{panel.id}/run", headers: headers, params: { widget_id: panel.widgets.first['id'] }, as: :json
    expect(response).to have_http_status(:ok)
    panel.update!(sharing: { 'mode' => 'admins' })
    post "#{path}/#{panel.id}/run", headers: headers, params: { widget_id: panel.widgets.first['id'] }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'rejects recipients outside the current account and does not disclose foreign panels' do
    outsider = create(:user)
    patch "#{path}/#{panel.id}", headers: admin.create_new_auth_token,
                                 params: { saved_report_panel: { sharing: { mode: 'agents', agent_ids: [outsider.id] } },
                                           expected_lock_version: panel.lock_version }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    foreign = create(:saved_report_panel)
    get "#{path}/#{foreign.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end

  it 'keeps a panel editable after one of its recipients leaves the account' do
    removed = create(:user, account: account, role: :agent)
    sharing = { 'mode' => 'agents', 'agent_ids' => [agent.id, removed.id] }
    panel.update!(sharing: sharing)
    account.account_users.find_by!(user_id: removed.id).destroy!
    2.times do |index|
      patch "#{path}/#{panel.id}", headers: admin.create_new_auth_token,
                                   params: { saved_report_panel: { name: "Renamed #{index}", sharing: sharing },
                                             expected_lock_version: panel.reload.lock_version }, as: :json
      expect(response).to have_http_status(:ok)
    end
    get "#{path}/#{panel.id}", headers: removed.create_new_auth_token
    expect(response).not_to have_http_status(:ok)
  end

  it 'lists, shows, runs and edits a panel whose author was deleted' do
    panel.update!(sharing: { 'mode' => 'account' })
    other = create(:user, account: account, role: :administrator)
    DeleteObjectJob.perform_now(admin)
    get path, headers: headers
    expect(response.parsed_body.sole).to include('id' => panel.id, 'created_by_id' => nil)
    get "#{path}/#{panel.id}", headers: headers
    expect(response).to have_http_status(:ok)
    post "#{path}/#{panel.id}/run", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    patch "#{path}/#{panel.id}", headers: other.create_new_auth_token,
                                 params: { saved_report_panel: { name: 'Adopted' }, expected_lock_version: panel.reload.lock_version }, as: :json
    expect(response).to have_http_status(:ok)
  end
end
