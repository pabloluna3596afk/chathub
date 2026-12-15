require 'rails_helper'

RSpec.describe 'Shopify order conversation authorization', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, email: 'shopper@example.test') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:hook) { create(:integrations_hook, :shopify, account: account, settings: { installation_generation: SecureRandom.uuid }) }
  let(:lookup) { instance_double(Shopify::OrderLookup, perform: [], selected_customer_id: 'gid://shopify/Customer/123') }
  let(:path) { "/api/v1/accounts/#{account.id}/integrations/shopify/orders" }
  let(:params) { { contact_id: contact.id, conversation_id: conversation.display_id, customer_id: 'gid://shopify/Customer/123' } }

  before do
    hook
    account.enable_features!('shopify_integration')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(Shopify::OrderLookup).to receive(:new).and_return(lookup)
  end

  [:get, :post].each do |method|
    it "allows #{method} for an agent with access to the conversation" do
      public_send(method, path, params: params, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:ok)
      expect(lookup).to have_received(:perform)
    end

    it "rejects #{method} for an agent outside the conversation inbox" do
      conversation.inbox.inbox_members.where(user: agent).destroy_all
      public_send(method, path, params: params, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:unauthorized)
      expect(lookup).not_to have_received(:perform)
    end

    it "rejects #{method} when the account feature is withdrawn" do
      account.disable_features!('shopify_integration')
      public_send(method, path, params: params, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:not_found)
      expect(lookup).not_to have_received(:perform)
    end

    it "rejects #{method} with a contact unrelated to the authorized conversation" do
      other_contact = create(:contact, account: account, email: 'other@example.test')
      public_send(method, path, params: params.merge(contact_id: other_contact.id), headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(lookup).not_to have_received(:perform)
    end

    it "rejects #{method} without a conversation" do
      public_send(method, path, params: params.except(:conversation_id), headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(lookup).not_to have_received(:perform)
    end

    it "rejects #{method} for a restricted participating-only role" do
      role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
      account.account_users.find_by!(user: agent).update!(custom_role: role)
      public_send(method, path, params: params, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:unauthorized)
      expect(lookup).not_to have_received(:perform)
    end

    it "allows #{method} for a participating-only role assigned to the conversation" do
      role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
      account.account_users.find_by!(user: agent).update!(custom_role: role)
      conversation.update!(assignee: agent)
      public_send(method, path, params: params, headers: agent.create_new_auth_token, as: :json)
      expect(response).to have_http_status(:ok)
      expect(lookup).to have_received(:perform)
    end
  end
end
