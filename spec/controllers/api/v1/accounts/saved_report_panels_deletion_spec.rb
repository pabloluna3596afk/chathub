require 'rails_helper'

RSpec.describe 'Deleting report panels', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin, sharing: { 'mode' => 'account' }) }
  let(:path) { "/api/v1/accounts/#{account.id}/saved_report_panels/#{panel.id}" }

  it 'allows an administrator to delete the panel without deleting account data' do
    panel
    expect { delete path, headers: admin.create_new_auth_token }.to change(SavedReportPanel, :count).by(-1)
    expect(response).to have_http_status(:no_content)
    expect(Account.exists?(account.id)).to be(true)
    expect(User.exists?(admin.id)).to be(true)
  end

  it 'denies deletion to a reader even when the whole account can read the panel' do
    panel
    expect { delete path, headers: agent.create_new_auth_token }.not_to change(SavedReportPanel, :count)
    expect(response).to have_http_status(:forbidden)
    expect(panel.reload.sharing).to eq('mode' => 'account')
  end

  it 'does not allow an administrator to delete a panel from another account' do
    foreign = create(:saved_report_panel)
    expect do
      delete "/api/v1/accounts/#{account.id}/saved_report_panels/#{foreign.id}", headers: admin.create_new_auth_token
    end.not_to change(SavedReportPanel, :count)
    expect(response).to have_http_status(:not_found)
  end
end
