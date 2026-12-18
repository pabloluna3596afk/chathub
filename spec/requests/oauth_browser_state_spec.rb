require 'rails_helper'

RSpec.describe 'OAuth browser binding', :real_redis, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:other_admin) { create(:user, account: account, role: :administrator) }
  let(:code) { 'oauth-code' }
  let(:state) { account.to_sgid(expires_in: 15.minutes, nonce: SecureRandom.hex(16)).to_s }
  let(:exchange) { stub_request(:post, 'https://accounts.google.com/o/oauth2/token').to_return(status: 400) }

  before { exchange }

  it 'issues different nonces and a browser cookie on each authorization' do
    post "/api/v1/accounts/#{account.id}/google/authorization", headers: admin.create_new_auth_token
    first = URI.decode_www_form(URI(response.parsed_body['url']).query).to_h.fetch('state')
    post "/api/v1/accounts/#{account.id}/google/authorization", headers: admin.create_new_auth_token
    second = URI.decode_www_form(URI(response.parsed_body['url']).query).to_h.fetch('state')

    expect(second).not_to eq(first)
    expect(Redis::Alfred.ttl("oauth:google:#{Digest::SHA256.hexdigest(second)}")).to be_between(1, 900)
    expect(response.headers['Set-Cookie'].to_s).to include('google_oauth_state=', 'httponly', 'samesite=lax')
  end

  it 'exchanges the code only once even if an old browser cookie is restored' do
    set_oauth_state_cookie('google', state, account: account, user: admin)
    browser_cookie = cookies['google_oauth_state']
    get '/google/callback', params: { code: code, state: state }
    cookies['google_oauth_state'] = browser_cookie
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).to have_been_requested.once
  end

  it 'rejects a callback from another browser before token exchange' do
    set_oauth_state_cookie('google', state, account: account, user: admin)
    cookies.delete('google_oauth_state')
    get '/google/callback', params: { code: code, state: state }

    expect(response).to redirect_to('/')
    expect(exchange).not_to have_been_requested
  end

  it 'rejects state for another account even with a matching browser cookie' do
    set_oauth_state_cookie('google', state, account: create(:account), user: admin)
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).not_to have_been_requested
  end

  it 'rejects the callback after the initiating administrator loses access' do
    set_oauth_state_cookie('google', state, account: account, user: admin)
    admin.account_users.find_by!(account: account).update!(role: :agent)
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).not_to have_been_requested
  end

  it 'rejects state after its server expiry' do
    set_oauth_state_cookie('google', state, account: account, user: admin)
    Redis::Alfred.expire("oauth:google:#{Digest::SHA256.hexdigest(state)}", 0)
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).not_to have_been_requested
  end

  [nil, 'wrong-state'].each do |invalid_state|
    it "rejects absent or incorrect state #{invalid_state.inspect}" do
      set_oauth_state_cookie('google', state, account: account, user: admin)
      get '/google/callback', params: { code: code, state: invalid_state }

      expect(exchange).not_to have_been_requested
    end
  end

  it 'rejects a different signed-in user in the same browser' do
    set_oauth_state_cookie('google', state, account: account, user: admin)
    get '/google/callback', params: { code: code, state: state }, headers: other_admin.create_new_auth_token

    expect(exchange).not_to have_been_requested
  end

  it 'accepts the initiating browser credentials without API headers' do
    cookies['cw_d_session_info'] = admin.create_new_auth_token.to_json
    set_oauth_state_cookie('google', state, account: account, user: admin)
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).to have_been_requested.once
  end

  it 'rejects another browser-signed-in user without API headers' do
    cookies['cw_d_session_info'] = admin.create_new_auth_token.to_json
    set_oauth_state_cookie('google', state, account: account, user: admin)
    cookies['cw_d_session_info'] = other_admin.create_new_auth_token.to_json
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).not_to have_been_requested
  end

  it 'rejects the callback after the initiating browser signs out' do
    cookies['cw_d_session_info'] = admin.create_new_auth_token.to_json
    set_oauth_state_cookie('google', state, account: account, user: admin)
    cookies.delete('cw_d_session_info')
    get '/google/callback', params: { code: code, state: state }

    expect(exchange).not_to have_been_requested
  end

  ['invalid-json', '["invalid"]', '{"uid":2}'].each do |auth_cookie|
    it "rejects malformed browser credentials #{auth_cookie}" do
      set_oauth_state_cookie('google', state, account: account, user: admin)
      cookies['cw_d_session_info'] = auth_cookie
      get '/google/callback', params: { code: code, state: state }

      expect(exchange).not_to have_been_requested
    end
  end
end
