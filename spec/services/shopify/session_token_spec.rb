require 'rails_helper'

RSpec.describe Shopify::SessionToken do
  let(:secret) { 'signed-session-test-secret' }
  let(:payload) do
    { 'dest' => 'https://store.myshopify.com', 'iss' => 'https://store.myshopify.com/admin',
      'sub' => '123', 'aud' => 'client-id', 'exp' => 1.minute.from_now.to_i, 'nbf' => 1.minute.ago.to_i }
  end
  let(:token) { JWT.encode(payload, secret, 'HS256') }

  before do
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('signed-session-test-secret')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('client-id')
  end

  it 'verifies a signed Shopify token' do
    expect(described_class.verify_payload!(token)).to eq(payload)
    expect(described_class.verify!(token)).to eq('store.myshopify.com')
  end

  it 'rejects a forged signature' do
    forged = JWT.encode(payload, 'another-secret', 'HS256')
    expect { described_class.verify!(forged) }.to raise_error(described_class::Invalid)
  end

  {
    'exp' => -> { 1.minute.ago.to_i },
    'nbf' => -> { 1.minute.from_now.to_i },
    'aud' => 'another-app',
    'iss' => 'https://other.myshopify.com/admin',
    'dest' => 'https://store.myshopify.com.evil.example',
    'sub' => ''
  }.each do |claim, value|
    it "rejects an invalid #{claim} even with a valid signature" do
      payload[claim] = value.respond_to?(:call) ? value.call : value
      expect { described_class.verify!(token) }.to raise_error(described_class::Invalid)
    end
  end

  %w[exp nbf aud iss dest sub].each do |claim|
    it "requires #{claim}" do
      payload.delete(claim)
      expect { described_class.verify!(token) }.to raise_error(described_class::Invalid)
    end
  end
end
