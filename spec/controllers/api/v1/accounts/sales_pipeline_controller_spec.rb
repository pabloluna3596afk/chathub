require 'rails_helper'

RSpec.describe 'Sales pipeline settings API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:path) { "/api/v1/accounts/#{account.id}/sales_pipeline" }

  before { account.enable_features!('sales_pipeline') }

  it 'allows agents to read and only administrators to activate and configure' do
    get path, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('activated' => false)

    post "#{path}/activate", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    post "#{path}/activate", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['stages'].length).to eq(6)
    expect(response.parsed_body['lost_reasons'].length).to eq(6)
  end

  it 'rejects string IDs and reentry days outside the documented range' do
    Pipelines::ActivateService.new(account: account).perform

    patch path, params: { settings: { appointment_stage_id: '1' } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    patch path, params: { settings: { reentry_days: 91 } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'reorders the complete open stage set through the documented POST route' do
    Pipelines::ActivateService.new(account: account).perform
    url = "/api/v1/accounts/#{account.id}/pipeline_stages/reorder"
    ids = account.pipeline_stages.where(kind: 'open').order(:position, :id).pluck(:id)

    post url, params: { ids: ids.reverse }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(account.pipeline_stages.where(kind: 'open').order(:position, :id).pluck(:id)).to eq(ids.reverse)
  end
end
