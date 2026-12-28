require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::Oauth do
  before do
    allow(described_class).to receive_messages(client_id: 'local-id', client_secret: 'local-secret')
  end

  it 'R4-03 distinguishes revoked consent from a temporary token failure' do
    stub_request(:post, described_class::TOKEN_URL).to_return(status: 400, body: { error: 'invalid_grant' }.to_json,
                                                              headers: { 'Content-Type' => 'application/json' })
    expect { described_class.refresh_access_token('local-refresh') }.to raise_error do |error|
      expect(error.class.name).to eq('Integrations::GoogleCalendar::Oauth::AuthorizationExpired')
    end
  end

  it 'R4-03 does not label a temporary provider failure as revoked permission' do
    stub_request(:post, described_class::TOKEN_URL).to_return(status: 503, body: { error: 'temporarily_unavailable' }.to_json,
                                                              headers: { 'Content-Type' => 'application/json' })
    expect { described_class.refresh_access_token('local-refresh') }.to raise_error(RuntimeError, /Google token refresh failed/)
  end

  it 'keeps the successful refresh contract' do
    tokens = { 'access_token' => 'new-local-token', 'expires_in' => 3600 }
    stub_request(:post, described_class::TOKEN_URL).to_return(status: 200, body: tokens.to_json,
                                                              headers: { 'Content-Type' => 'application/json' })
    expect(described_class.refresh_access_token('local-refresh')).to eq(tokens)
  end
end
