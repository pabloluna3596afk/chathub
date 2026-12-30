require 'rails_helper'

RSpec.describe 'Task template account isolation', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:team) { create(:team, account: account) }
  let(:other_team) { create(:team, account: other_account) }
  let(:template) { account.task_templates.create!(key: 'follow_up', title: 'Follow up', default_team: team) }
  let(:path) { "/api/v1/accounts/#{account.id}/task_templates" }

  it 'does not create a template with a team from another account' do
    other_team
    expect do
      post path, headers: admin.create_new_auth_token,
                 params: { task_template: { key: 'follow_up', title: 'Follow up', default_team_id: other_team.id } }, as: :json
    end.not_to change(account.task_templates, :count)

    expect(response).to have_http_status(:not_found)
  end

  it 'does not replace the default team with a team from another account' do
    patch "#{path}/#{template.id}", headers: admin.create_new_auth_token,
                                    params: { task_template: { default_team_id: other_team.id } }, as: :json

    expect(response).to have_http_status(:not_found)
    expect(template.reload.default_team).to eq(team)
  end

  it 'accepts a team from the same account' do
    post path, headers: admin.create_new_auth_token,
               params: { task_template: { key: 'follow_up', title: 'Follow up', default_team_id: team.id } }, as: :json

    expect(response).to have_http_status(:success)
    expect(account.task_templates.last.default_team).to eq(team)
  end

  it 'allows removing the default team' do
    patch "#{path}/#{template.id}", headers: admin.create_new_auth_token,
                                    params: { task_template: { default_team_id: nil } }, as: :json

    expect(response).to have_http_status(:success)
    expect(template.reload.default_team).to be_nil
  end
end
