require 'rails_helper'

# Stub class for ShopifyAPI response
class ShopifyAPIResponse
  attr_reader :body

  def initialize(body)
    @body = body
  end
end

RSpec.describe 'Shopify Integration API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:unauthorized_agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, email: 'test@example.com', phone_number: '+1234567890') }

  describe 'POST /api/v1/accounts/:account_id/integrations/shopify/auth' do
    let(:shop_domain) { 'test-store.myshopify.com' }

    context 'when it is an authenticated user' do
      it 'returns a redirect URL for Shopify OAuth' do
        post "/api/v1/accounts/#{account.id}/integrations/shopify/auth",
             params: { shop_domain: shop_domain },
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to have_key('redirect_url')
        expect(response.parsed_body['redirect_url']).to include(shop_domain)
      end

      it 'returns error when shop domain is missing' do
        post "/api/v1/accounts/#{account.id}/integrations/shopify/auth",
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq('Shop domain is required')
      end
    end

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/api/v1/accounts/#{account.id}/integrations/shopify/auth",
             params: { shop_domain: shop_domain },
             as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe 'GET /api/v1/accounts/:account_id/integrations/shopify/orders' do
    let!(:hook) { create(:integrations_hook, :shopify, account: account) }
    let(:graphql_url) { "https://#{hook.reference_id}/admin/api/#{Shopify::ApiContext::API_VERSION}/graphql.json" }
    let(:orders_path) { "/api/v1/accounts/#{account.id}/integrations/shopify/orders" }

    context 'when it is an authenticated user' do
      let(:customer_query) { 'email:"test@example.com" OR phone:"+1234567890"' }
      let(:order_node) do
        {
          legacyResourceId: '456',
          email: 'test@example.com',
          createdAt: '2026-11-01T12:00:00Z',
          displayFulfillmentStatus: 'PARTIALLY_FULFILLED',
          displayFinancialStatus: 'PARTIALLY_PAID',
          totalPriceSet: { shopMoney: { amount: '100.00', currencyCode: 'CAD' } }
        }
      end
      let(:customers) { [{ orders: { nodes: [order_node] } }] }
      let(:graphql_response) { { data: { customers: { nodes: customers } } } }
      let(:provider_status) { 200 }

      before do
        allow(Shopify::ApiContext).to receive(:setup!).and_call_original
        allow(GlobalConfigService).to receive(:load).and_call_original
        allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('public-client')
        allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('public-secret')
        stub_request(:post, graphql_url)
          .with(headers: { 'X-Shopify-Access-Token' => hook.access_token },
                body: { query: Shopify::OrderLookup::QUERY, variables: { customerQuery: customer_query, orderLimit: 50 } })
          .to_return(status: provider_status, body: graphql_response.to_json, headers: { 'Content-Type' => 'application/json' })
      end

      it 'returns the existing sidebar response fields' do
        get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.fetch('orders').sole).to eq(
          'id' => 456,
          'email' => 'test@example.com',
          'created_at' => '2026-11-01T12:00:00Z',
          'total_price' => '100.00',
          'currency' => 'CAD',
          'fulfillment_status' => 'partial',
          'financial_status' => 'partially_paid',
          'admin_url' => "https://#{hook.reference_id}/admin/orders/456"
        )
      end

      it 'returns an error when contact has no email or phone' do
        contact_without_info = create(:contact, account: account)

        get orders_path, params: { contact_id: contact_without_info.id }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq('Contact information missing')
        expect(WebMock).not_to have_requested(:post, graphql_url)
      end

      context 'with only a phone number' do
        let(:contact) { create(:contact, account: account, email: nil, phone_number: '+1234567890') }
        let(:customer_query) { 'phone:"+1234567890"' }

        it 'finds the customer by phone' do
          get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders').pluck('id')).to eq([456])
        end
      end

      context 'when no customer matches' do
        let(:customers) { [] }

        it 'returns no orders' do
          get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders')).to eq([])
        end
      end

      context 'when the matched customer has no orders' do
        let(:customers) { [{ orders: { nodes: [] } }] }

        it 'returns no orders' do
          get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders')).to eq([])
        end
      end

      context 'when Shopify returns GraphQL errors with HTTP 200' do
        let(:graphql_response) { { errors: [{ message: 'Access denied for orders field' }], data: nil } }

        it 'returns an error for the sidebar' do
          get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('error')).to eq('Shopify could not load orders')
        end
      end

      context 'when Shopify rejects the access token' do
        let(:provider_status) { 401 }
        let(:graphql_response) { { errors: 'Invalid API key or access token' } }

        it 'returns an error for the sidebar' do
          get orders_path, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('error')).to include('Invalid API key or access token')
        end
      end
    end

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/integrations/shopify/orders",
            params: { contact_id: contact.id },
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe 'DELETE /api/v1/accounts/:account_id/integrations/shopify' do
    let(:admin) { create(:user, account: account, role: :administrator) }

    before do
      create(:integrations_hook, :shopify, account: account)
    end

    context 'when it is an administrator' do
      it 'deletes the shopify integration' do
        expect do
          delete "/api/v1/accounts/#{account.id}/integrations/shopify",
                 headers: admin.create_new_auth_token,
                 as: :json
        end.to change { account.hooks.count }.by(-1)

        expect(response).to have_http_status(:ok)
      end
    end

    context 'when it is an agent' do
      it 'returns unauthorized and keeps the integration' do
        expect do
          delete "/api/v1/accounts/#{account.id}/integrations/shopify",
                 headers: agent.create_new_auth_token,
                 as: :json
        end.not_to(change { account.hooks.count })

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        delete "/api/v1/accounts/#{account.id}/integrations/shopify",
               as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
