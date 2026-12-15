require 'rails_helper'

RSpec.describe 'Saved report panel capabilities', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels/capabilities" }

  it 'returns the collection catalog without requiring a persisted panel' do
    get path, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('schema_version' => 2, 'execution_enabled' => true)
  end

  it 'uses report authorization for every request' do
    get path, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'does not allow an administrator to read another account catalog' do
    foreign_account = create(:account)
    get "/api/v1/accounts/#{foreign_account.id}/saved_report_panels/capabilities", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'keeps panels exclusive to administrators even with the Enterprise report_manage role' do
    role = create(:custom_role, account: account, permissions: ['report_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    get path, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
