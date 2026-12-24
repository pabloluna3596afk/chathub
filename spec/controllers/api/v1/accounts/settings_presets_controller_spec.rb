require 'rails_helper'

RSpec.describe 'Settings presets permissions', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }

  before { account.enable_features!('custom_attributes', 'labels', 'macros', 'canned_responses') }

  it 'allows an administrator to activate the whole food attribute group' do
    ids = Presets::SettingsCatalog.items('attributes').select { |item| item[:group] == 'food' }.pluck(:id)
    post "/api/v1/accounts/#{account.id}/settings_presets", headers: admin.create_new_auth_token,
                                                            params: { area: 'attributes', preset_ids: ids }, as: :json
    expect(response).to have_http_status(:success)
    expect(account.custom_attribute_definitions.count).to eq(8)
  end

  it 'rejects catalog reads and activation by an agent without creating resources' do
    headers = agent.create_new_auth_token
    get "/api/v1/accounts/#{account.id}/settings_presets", headers: headers, params: { area: 'attributes' }
    expect(response).to have_http_status(:unauthorized)
    post "/api/v1/accounts/#{account.id}/settings_presets", headers: headers,
                                                            params: { area: 'attributes', preset_ids: ['table_number'] }, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(account.custom_attribute_definitions.count).to eq(0)
  end

  it 'rejects an administrator from another account' do
    outsider = create(:user, account: create(:account), role: :administrator)
    post "/api/v1/accounts/#{account.id}/settings_presets", headers: outsider.create_new_auth_token,
                                                            params: { area: 'attributes', preset_ids: ['table_number'] }, as: :json
    expect(response).not_to have_http_status(:success)
    expect(account.custom_attribute_definitions.count).to eq(0)
  end

  it 'rejects an unknown preset before creating resources' do
    post "/api/v1/accounts/#{account.id}/settings_presets", headers: admin.create_new_auth_token,
                                                            params: { area: 'attributes', preset_ids: ['unknown'] }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.custom_attribute_definitions.count).to eq(0)
  end
end
