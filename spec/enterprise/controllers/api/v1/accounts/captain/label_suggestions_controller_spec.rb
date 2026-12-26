require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::Captain::LabelSuggestions', type: :request do
  let(:account) { learning_account }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:path) { "/api/v1/accounts/#{account.id}/captain/label_suggestions" }

  before { allow(Llm::Config).to receive(:api_key_configured?).and_return(true) }

  it 'requires a signed-in user' do
    get path

    expect(response).to have_http_status(:unauthorized)
  end

  it 'refuses agents' do
    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
  end

  it 'gives administrators the panel with the states decided by the server' do
    get path, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('available' => true, 'mode' => 'off', 'status' => 'studying', 'overall_tenths' => nil,
                                            'goal_tenths' => 8, 'labels_total' => 2)
  end

  it 'does not show the data of another account' do
    other = learning_account
    other_admin = create(:user, account: other, role: :administrator)

    get "/api/v1/accounts/#{account.id}/captain/label_suggestions", headers: other_admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
