require 'rails_helper'

RSpec.describe 'Session inventory after email confirmation', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, password: 'Test@123456', skip_confirmation: false) }
  let(:other_user) { create(:user, account: create(:account)) }

  let(:confirmation_headers) do
    post user_confirmation_path, params: { confirmation_token: user.confirmation_token }, as: :json
    response.headers.slice('access-token', 'client', 'uid')
  end
  let(:confirmation_session) { user.user_sessions.find_by!(client_id: confirmation_headers['client']) }

  let(:login_headers) do
    confirmation_headers
    post '/auth/sign_in', params: { email: user.email, password: 'Test@123456' }, as: :json
    response.headers.slice('access-token', 'client', 'uid')
  end

  it 'lists both browsers once and identifies the confirmation browser as current' do
    login_headers
    expect(response).to have_http_status(:ok)
    expect(user.reload.tokens.size).to eq(2)
    expect(user.user_sessions.count).to eq(2)

    get '/api/v1/profile/sessions', headers: confirmation_headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.size).to eq(2)
    expect(response.parsed_body.find { |item| item['id'] == confirmation_session.id }['current']).to be true
  end

  it 'isolates the inventory and revocation between two accounts' do
    other_headers = other_user.create_new_auth_token
    other_session = other_user.user_sessions.create!(client_id: other_headers['client'])
    get '/api/v1/profile/sessions', headers: login_headers, as: :json
    expect(response.parsed_body.map { |item| item['id'] }).not_to include(other_session.id)
    delete "/api/v1/profile/sessions/#{other_session.id}", headers: login_headers, as: :json
    expect(response).to have_http_status(:not_found)
    delete "/api/v1/profile/sessions/#{confirmation_session.id}", headers: other_headers, as: :json
    expect(response).to have_http_status(:not_found)
    expect(user.user_sessions.exists?(id: confirmation_session.id)).to be true
    get '/api/v1/profile', headers: other_headers, as: :json
    expect(response).to have_http_status(:ok)
  end

  it 'revokes the confirmation session from the second browser and keeps that browser signed in' do
    delete "/api/v1/profile/sessions/#{confirmation_session.id}", headers: login_headers, as: :json
    expect(response).to have_http_status(:ok)
    get '/api/v1/profile', headers: confirmation_headers, as: :json
    expect(response).to have_http_status(:unauthorized)
    get '/api/v1/profile', headers: login_headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(user.user_sessions.count).to eq(1)
  end

  it 'does not create another session when the confirmation link is reused' do
    token = user.confirmation_token
    post user_confirmation_path, params: { confirmation_token: token }, as: :json
    expect(response).to have_http_status(:ok)
    expect(user.user_sessions.count).to eq(1)
    post user_confirmation_path, params: { confirmation_token: token }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(user.reload.tokens.size).to eq(1)
    expect(user.user_sessions.count).to eq(1)
  end

  it 'keeps the token and inventory within the existing device cap' do
    allow(DeviseTokenAuth).to receive(:max_number_of_devices).and_return(2)
    2.times do
      headers = user.create_new_auth_token
      user.user_sessions.create!(client_id: headers['client'])
    end
    post user_confirmation_path, params: { confirmation_token: user.confirmation_token }, as: :json
    expect(response).to have_http_status(:ok)
    expect(user.reload.tokens.size).to eq(2)
    expect(user.user_sessions.pluck(:client_id)).to match_array(user.tokens.keys)
    expect(user.user_sessions.where(client_id: response.headers['client']).count).to eq(1)
  end
end
