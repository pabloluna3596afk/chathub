require 'rails_helper'

RSpec.describe Shopify::IntegrationHelper do
  include described_class

  it 'requests catalog scopes in OAuth without expanding existing order requirements' do
    expect(described_class::OAUTH_SCOPES).to include('read_products', 'read_inventory')
    expect(described_class::REQUIRED_SCOPES).to eq(%w[read_customers read_orders read_fulfillments])
  end

  describe '#verify_oauth_query!' do
    let(:secret) { 'local-oauth-secret' }
    let(:timestamp) { Time.current.to_i.to_s }
    let(:oauth_params) do
      { 'code' => 'local-code', 'shop' => 'test-store.myshopify.com', 'timestamp' => timestamp, 'state' => 'local-state', 'host' => 'local' }
    end
    let(:query_parameters) do
      oauth_params.merge('hmac' => OpenSSL::HMAC.hexdigest('SHA256', secret, oauth_params.sort.map { |key, value| "#{key}=#{value}" }.join('&')))
    end
    let(:request) { instance_double(ActionDispatch::Request, query_parameters: query_parameters) }
    let(:params) { ActionController::Parameters.new(query_parameters) }

    before do
      allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
      allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return(secret)
    end

    it 'accepts the current Shopify OAuth query with a valid signature' do
      expect(verify_oauth_query!).to be_nil
    end

    it 'rejects an invalid signature' do
      query_parameters['hmac'] = 'invalid'

      expect { verify_oauth_query! }.to raise_error(Shopify::Installation::Invalid, 'Invalid Shopify OAuth signature')
    end

    context 'with an expired signed timestamp' do
      let(:timestamp) { 11.minutes.ago.to_i.to_s }

      it 'rejects the callback' do
        expect { verify_oauth_query! }.to raise_error(Shopify::Installation::Invalid, 'Invalid Shopify OAuth signature')
      end
    end

    context 'with a future signed timestamp' do
      let(:timestamp) { 11.minutes.from_now.to_i.to_s }

      it 'rejects the callback' do
        expect { verify_oauth_query! }.to raise_error(Shopify::Installation::Invalid, 'Invalid Shopify OAuth signature')
      end
    end

    context 'with a malformed signed timestamp' do
      let(:timestamp) { 'not-a-timestamp' }

      it 'rejects the callback' do
        expect { verify_oauth_query! }.to raise_error(Shopify::Installation::Invalid, 'Invalid Shopify OAuth signature')
      end
    end

    it 'rejects missing fields and non-string query values before initializing the API' do
      allow(Shopify::ApiContext).to receive(:setup!)
      [oauth_params, query_parameters.merge('code' => ['local-code']), query_parameters.merge('timestamp' => 123),
       query_parameters.merge('shop' => nil), query_parameters.merge('state' => { 'value' => 'local-state' })].each do |invalid_query|
        allow(request).to receive(:query_parameters).and_return(invalid_query)

        expect { verify_oauth_query! }.to raise_error(Shopify::Installation::Invalid, 'Invalid Shopify OAuth callback parameters')
      end
      expect(Shopify::ApiContext).not_to have_received(:setup!)
    end
  end

  describe '#client_id' do
    it 'loads client_id from GlobalConfigService' do
      expect(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil)
      client_id
    end
  end

  describe '#client_secret' do
    it 'loads client_secret from GlobalConfigService' do
      expect(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil)
      client_secret
    end
  end
end
