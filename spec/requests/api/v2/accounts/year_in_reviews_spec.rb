require 'rails_helper'

RSpec.describe 'Annual review cache', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }

  it 'returns only the current account review for the signed-in user' do
    user.update!(ui_settings: {
                   "year_in_review_#{account.id}_2026" => { year: 2026, total_conversations: 3 },
                   'year_in_review_999999_2026' => { year: 2026, total_conversations: 50 }
                 })
    expect(YearInReviewBuilder).not_to receive(:new)

    get "/api/v2/accounts/#{account.id}/year_in_review", headers: user.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq('year' => 2026, 'total_conversations' => 3)
  end

  it 'does not calculate annual metrics inside a web request when no review is ready' do
    expect(YearInReviewBuilder).not_to receive(:new)

    get "/api/v2/accounts/#{account.id}/year_in_review", headers: user.create_new_auth_token

    expect(response).to have_http_status(:not_found)
  end
end
