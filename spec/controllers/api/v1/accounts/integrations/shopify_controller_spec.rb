require 'rails_helper'

RSpec.describe 'Shopify Integration API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:unauthorized_agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, email: 'test@example.com', phone_number: '+1234567890') }

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
  end

  describe 'POST /api/v1/accounts/:account_id/integrations/shopify/auth' do
    let(:agent) { create(:user, account: account, role: :administrator) }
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

  describe 'installation linking without an existing hook' do
    let(:admin) { create(:user, account: account, role: :administrator) }
    let(:link_path) { "/api/v1/accounts/#{account.id}/integrations/shopify" }

    it 'starts the administrator link session' do
      get "#{link_path}/link_session", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('csrf_token')).to be_present
    end

    it 'does not let an agent start a link session' do
      get "#{link_path}/link_session", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'previews the pending installation' do
      nonce = ShopifyInstallationIntent.issue!(shop: 'test-store.myshopify.com')
      post "#{link_path}/link_preview", params: { nonce: nonce }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('shop' => 'test-store.myshopify.com', 'account' => { 'id' => account.id, 'name' => account.name })
    end

    it 'requires a link session before consuming an installation' do
      post "#{link_path}/link", params: { nonce: 'a' * 64 }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'returns an error for a malformed installation nonce' do
      post "#{link_path}/link_preview", params: { nonce: 'invalid' }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to eq('error' => 'Invalid installation nonce', 'code' => 'expired')
    end

    it 'returns an error for an expired installation' do
      nonce = ShopifyInstallationIntent.issue!(shop: 'test-store.myshopify.com')
      ShopifyInstallationIntent.lookup!(nonce).update!(expires_at: 1.minute.ago)
      post "#{link_path}/link_preview", params: { nonce: nonce }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to eq('error' => 'Installation authorization expired. Open the app in Shopify again.', 'code' => 'expired')
    end
  end

  describe 'GET /api/v1/accounts/:account_id/integrations/shopify/orders' do
    let!(:hook) do
      create(:integrations_hook, :shopify, account: account,
                                           settings: { scope: Shopify::IntegrationHelper::REQUIRED_SCOPES.join(','),
                                                       installation_generation: SecureRandom.uuid },
                                           shopify_token_metadata: { access_token_expires_at: 1.hour.from_now.to_i })
    end
    let(:graphql_url) { "https://#{hook.reference_id}/admin/api/#{Shopify::ApiContext::API_VERSION}/graphql.json" }
    let(:orders_path) { "/api/v1/accounts/#{account.id}/integrations/shopify/orders" }
    let(:conversation) { create(:conversation, account: account, contact: contact) }

    context 'when it is an authenticated user' do
      let(:customer_query) { 'email:"test@example.com" OR phone:"+1234567890"' }
      let(:order_node) do
        {
          legacyResourceId: '456',
          name: '#1001',
          email: 'test@example.com',
          createdAt: '2026-11-01T12:00:00Z',
          displayFulfillmentStatus: 'PARTIALLY_FULFILLED',
          displayFinancialStatus: 'PARTIALLY_PAID',
          lineItems: { nodes: [], pageInfo: { hasNextPage: false } },
          totalPriceSet: { shopMoney: { amount: '100.00', currencyCode: 'CAD' } },
          fulfillments: [{ id: 'gid://shopify/Fulfillment/789', status: 'SUCCESS',
                           trackingInfo: [{ company: 'Carrier', number: 'TRACK123', url: 'https://carrier.example/track/123' }] }]
        }
      end
      let(:customer) do
        { id: 'gid://shopify/Customer/123', displayName: 'Morgan Lee', email: contact.email,
          phone: contact.phone_number, orders: { nodes: [order_node], pageInfo: { hasNextPage: false, endCursor: nil } } }
      end
      let(:customers) { [customer] }
      let(:graphql_response) { { data: { customers: { nodes: customers } } } }
      let(:provider_status) { 200 }

      before do
        allow(Shopify::ApiContext).to receive(:setup!).and_call_original
        create(:inbox_member, inbox: conversation.inbox, user: agent)
        allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('public-client')
        allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('public-secret')
        stub_request(:post, graphql_url)
          .with(headers: { 'X-Shopify-Access-Token' => hook.access_token },
                body: { query: Shopify::OrderLookup::QUERY, variables: { customerQuery: customer_query, orderLimit: 5, after: nil } })
          .to_return(status: provider_status, body: graphql_response.to_json, headers: { 'Content-Type' => 'application/json' })
      end

      it 'returns the existing sidebar response fields' do
        get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.fetch('orders').sole).to eq(
          'id' => 456,
          'email' => 'test@example.com',
          'created_at' => '2026-11-01T12:00:00Z',
          'total_price' => '100.00',
          'currency' => 'CAD',
          'fulfillment_status' => 'partial',
          'financial_status' => 'partially_paid',
          'admin_url' => "https://#{hook.reference_id}/admin/orders/456",
          'name' => '#1001',
          'line_items' => [],
          'fulfillments' => [{ 'id' => 'gid://shopify/Fulfillment/789', 'status' => 'SUCCESS',
                               'tracking_info' => [{ 'company' => 'Carrier', 'number' => 'TRACK123',
                                                     'url' => 'https://carrier.example/track/123' }] }]
        )
        expect(response.parsed_body).to include('order_limit' => 50, 'order_window_days' => 60)
      end

      it 'returns an error when contact has no email or phone' do
        contact_without_info = create(:contact, account: account)
        conversation.update!(contact: contact_without_info)

        get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact_without_info.id },
                         headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq('Contact information missing')
        expect(WebMock).not_to have_requested(:post, graphql_url)
      end

      context 'with only a phone number' do
        let(:contact) { create(:contact, account: account, email: nil, phone_number: '+1234567890') }
        let(:customer_query) { 'phone:"+1234567890"' }

        it 'finds the customer by phone' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders').pluck('id')).to eq([456])
        end
      end

      context 'when no customer matches' do
        let(:customers) { [] }

        it 'returns no orders' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders')).to eq([])
        end
      end

      context 'when Shopify returns a non-exact match' do
        let(:customers) { [customer.merge(email: 'other@example.com', phone: '+1999999999')] }

        it 'does not expose the other customer history' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response.parsed_body.fetch('orders')).to eq([])
        end
      end

      context 'when customers share an identity' do
        let(:customers) do
          [customer,
           customer.merge(id: 'gid://shopify/Customer/124', displayName: 'Casey Lee',
                          orders: { nodes: [], pageInfo: { hasNextPage: false, endCursor: nil } })]
        end

        it 'requires selection without returning orders' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('customer_ids')).to eq(customers.pluck(:id))
          expect(response.parsed_body.fetch('customers')).to eq(
            [
              { 'id' => 'gid://shopify/Customer/123', 'displayName' => 'Morgan Lee',
                'email' => contact.email, 'phone' => contact.phone_number },
              { 'id' => 'gid://shopify/Customer/124', 'displayName' => 'Casey Lee',
                'email' => contact.email, 'phone' => contact.phone_number }
            ]
          )
          expect(response.parsed_body).not_to have_key('orders')
        end

        it 'returns only the selected customer orders' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: 'gid://shopify/Customer/124' },
                           headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders')).to eq([])
          expect(response.parsed_body.fetch('customer_id')).to eq('gid://shopify/Customer/124')
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'remembers the verified choice across requests without storing customer details' do
          auth = agent.create_new_auth_token
          post orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: 'gid://shopify/Customer/124' },
                            headers: auth, as: :json

          expect(contact.reload.shopify_customer).to eq('id' => 'gid://shopify/Customer/124', 'shop' => hook.reference_id,
                                                        'generation' => hook.settings.fetch('installation_generation'))
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: auth, as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body).to include('orders' => [], 'customer_id' => 'gid://shopify/Customer/124')
        end

        it 'discards a choice from another store even if the same numeric customer ID matches' do
          contact.update!(shopify_customer: { id: 'gid://shopify/Customer/124', shop: 'another-store.myshopify.com',
                                              generation: hook.settings.fetch('installation_generation') })
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body).to have_key('customers')
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'discards a choice from an earlier installation of the same store' do
          contact.update!(shopify_customer: { id: 'gid://shopify/Customer/124', shop: hook.reference_id, generation: SecureRandom.uuid })
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'does not share a choice with another contact in the same account' do
          contact.update!(shopify_customer: { id: 'gid://shopify/Customer/124', shop: hook.reference_id,
                                              generation: hook.settings.fetch('installation_generation') })
          other_contact = create(:contact, account: account, email: 'other@example.com', phone_number: nil)
          conversation.update!(contact: other_contact)
          stub_request(:post, graphql_url)
            .with(body: { query: Shopify::OrderLookup::QUERY, variables: { customerQuery: 'email:"other@example.com"', orderLimit: 5, after: nil } })
            .to_return(status: 200, body: { data: { customers: { nodes: customers.map { |row| row.merge(email: other_contact.email) } } } }.to_json,
                       headers: { 'Content-Type' => 'application/json' })
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: other_contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(other_contact.reload.shopify_customer).to be_nil
        end

        it 'invalidates the choice if Shopify no longer returns it for this contact' do
          contact.update!(shopify_customer: { id: 'gid://shopify/Customer/999', shop: hook.reference_id,
                                              generation: hook.settings.fetch('installation_generation') })
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'does not save a stale selection when contact identity changes during the provider request' do
          stub_request(:post, graphql_url).to_return do
            contact.update!(email: 'updated@example.com')
            { status: 200, body: graphql_response.to_json, headers: { 'Content-Type' => 'application/json' } }
          end
          post orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: 'gid://shopify/Customer/124' },
                            headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'does not load an unrelated selected customer' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: 'gid://shopify/Customer/999' },
                           headers: agent.create_new_auth_token, as: :json

          expect(response.parsed_body.fetch('orders')).to eq([])
        end

        it 'does not persist an unrelated customer ID sent as a selection' do
          post orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: 'gid://shopify/Customer/999' },
                            headers: agent.create_new_auth_token, as: :json

          expect(response.parsed_body).to include('orders' => [], 'customer_id' => nil)
          expect(contact.reload.shopify_customer).to be_nil
        end

        it 'requires a customer ID when saving a selection' do
          post orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                            as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(WebMock).not_to have_requested(:post, graphql_url)
        end
      end

      context 'when email and phone identify different customers' do
        let(:customers) { [customer.merge(phone: '+1999999999')] }

        it 'requires explicit selection even for a single partial match' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body).not_to have_key('orders')
        end
      end

      context 'with search syntax in the email' do
        let(:contact) { create(:contact, account: account, email: 'quoted"name@example.com', phone_number: nil) }
        let(:customer_query) { 'email:"quoted\\"name@example.com"' }

        it 'escapes the exact search value' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders').pluck('id')).to eq([456])
        end
      end

      it 'rejects malformed customer IDs before querying Shopify' do
        [123, '', nil, ['gid://shopify/Customer/123'], { id: '123' }, '123'].each do |invalid_id|
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id, customer_id: invalid_id },
                           headers: agent.create_new_auth_token, as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('error')).to eq('Invalid Shopify customer ID')
        end
        expect(WebMock).not_to have_requested(:post, graphql_url)
      end

      it 'rejects contacts from another account' do
        other_contact = create(:contact)
        get orders_path, params: { conversation_id: conversation.display_id, contact_id: other_contact.id }, headers: agent.create_new_auth_token,
                         as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(WebMock).not_to have_requested(:post, graphql_url)
      end

      it 'does not use a disabled hook' do
        hook.update!(status: :disabled)
        get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:not_found)
        expect(WebMock).not_to have_requested(:post, graphql_url)
      end

      context 'when the hook belongs to another account' do
        let!(:hook) do
          other_account = create(:account)
          other_account.enable_features!('shopify_integration')
          create(:integrations_hook, :shopify, account: other_account)
        end

        it 'does not use another account hook' do
          expect(hook.reload.account_id).not_to eq(account.id)
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:not_found)
          expect(WebMock).not_to have_requested(:post, graphql_url)
        end
      end

      it 'returns offline token errors without exposing orders' do
        allow(Shopify::ApiContext).to receive(:admin_client)
          .with(hook: hook).and_raise(Shopify::OfflineToken::ReauthorizationRequired, 'Reconnect your Shopify store to continue')
        get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body).to eq('error' => 'Reconnect your Shopify store to continue')
      end

      context 'when an order is unfulfilled' do
        let(:order_node) { super().merge(displayFulfillmentStatus: 'UNFULFILLED') }

        it 'returns an explicit unfulfilled status' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response.parsed_body.fetch('orders').sole.fetch('fulfillment_status')).to eq('unfulfilled')
        end
      end

      context 'with unsafe tracking URLs' do
        let(:order_node) do
          super().merge(fulfillments: [{ id: 'gid://shopify/Fulfillment/789', status: 'SUCCESS',
                                         trackingInfo: ['http://carrier.example/123', 'https://user:pass@carrier.example/123', 'invalid'].map do |url|
                                           { company: 'Carrier', number: 'TRACK123', url: url }
                                         end }])
        end

        it 'keeps tracking details but removes unsafe links' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          tracking = response.parsed_body.fetch('orders').sole.fetch('fulfillments').sole.fetch('tracking_info')
          expect(tracking.pluck('url')).to eq([nil, nil, nil])
          expect(tracking.pluck('number')).to eq(%w[TRACK123 TRACK123 TRACK123])
        end
      end

      context 'when the matched customer has no orders' do
        let(:customers) { [customer.merge(orders: { nodes: [], pageInfo: { hasNextPage: false, endCursor: nil } })] }

        it 'returns no orders' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('orders')).to eq([])
          expect(response.parsed_body.fetch('customer_id')).to eq(customer.fetch(:id))
        end
      end

      context 'when Shopify returns GraphQL errors with HTTP 200' do
        let(:graphql_response) { { errors: [{ message: 'Access denied for orders field' }], data: nil } }

        it 'returns an error for the sidebar' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('error')).to eq(
            'Shopify could not load customer data. Check customer data access and reconnect if required.'
          )
        end
      end

      context 'when Shopify rejects the access token' do
        let(:provider_status) { 401 }
        let(:graphql_response) { { errors: 'Invalid API key or access token' } }

        it 'returns an error for the sidebar' do
          get orders_path, params: { conversation_id: conversation.display_id, contact_id: contact.id }, headers: agent.create_new_auth_token,
                           as: :json

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.parsed_body.fetch('error')).to include('Invalid API key or access token')
        end
      end
    end

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/integrations/shopify/orders",
            params: { conversation_id: conversation.display_id, contact_id: contact.id },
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
      it 'disables the retained shopify integration' do
        expect do
          delete "/api/v1/accounts/#{account.id}/integrations/shopify",
                 headers: admin.create_new_auth_token,
                 as: :json
        end.to change { account.hooks.find_by!(app_id: 'shopify').status }.from('enabled').to('disabled')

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
