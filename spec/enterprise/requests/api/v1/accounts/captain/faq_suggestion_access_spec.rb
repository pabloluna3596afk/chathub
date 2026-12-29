require 'rails_helper'

RSpec.describe 'FAQ suggestion account access', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:headers) { { api_access_token: admin.access_token.token } }

  it 'loads the account before checking API access for its administrator' do
    get "/api/v1/accounts/#{account.id}/captain/faq_suggestions",
        params: { assistant_id: assistant.id }, headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'rejects a different account before checking API access' do
    get "/api/v1/accounts/#{other_account.id}/captain/faq_suggestions", headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
