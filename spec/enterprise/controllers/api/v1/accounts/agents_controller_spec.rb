require 'rails_helper'

RSpec.describe 'Agents API', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let!(:admin) { create(:user, custom_attributes: { test: 'test' }, account: account, role: :administrator) }

  describe 'PATCH /api/v1/accounts/{account.id}/agents/{id}' do
    let(:custom_role) { create(:custom_role, account: account, permissions: ['contact_manage']) }
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:account_user) { agent.account_users.find_by!(account: account) }

    before do
      account.enable_features!('custom_roles')
      account_user.update!(custom_role: custom_role)
    end

    it 'preserves the custom role when updating only availability' do
      patch "/api/v1/accounts/#{account.id}/agents/#{agent.id}",
            params: { agent: { availability: 'busy' } }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(account_user.reload).to have_attributes(availability: 'busy', custom_role_id: custom_role.id)
      expect(account_user.permissions).to contain_exactly('contact_manage', 'custom_role')
    end

    it 'clears the custom role when explicitly requested' do
      patch "/api/v1/accounts/#{account.id}/agents/#{agent.id}",
            params: { agent: { role: 'agent' }, custom_role_id: nil }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(account_user.reload.custom_role).to be_nil
    end

    it 'replaces the custom role when explicitly requested' do
      replacement = create(:custom_role, account: account, permissions: ['report_manage'])

      patch "/api/v1/accounts/#{account.id}/agents/#{agent.id}",
            params: { agent: { role: 'agent' }, custom_role_id: replacement.id }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(account_user.reload.custom_role).to eq(replacement)
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/agents' do
    context 'when the account has reached its agent limit' do
      params = { name: 'NewUser', email: Faker::Internet.email, role: :agent }

      before do
        account.update(limits: { agents: 4 })
        create_list(:user, 4, account: account, role: :agent)
      end

      it 'prevents adding a new agent and returns a payment required status' do
        post "/api/v1/accounts/#{account.id}/agents", params: params, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:payment_required)
        expect(response.body).to include('Account limit exceeded. Please purchase more licenses')
      end

      it 'prevents adding an agent if the last seat is consumed before creation' do
        account.update!(limits: { agents: account.account_users.count + 1 })
        competing_agent_created = false

        allow(AgentBuilder).to receive(:new).and_wrap_original do |method, *args|
          unless competing_agent_created
            create(:user, account: account, role: :agent)
            competing_agent_created = true
          end

          method.call(*args)
        end

        post "/api/v1/accounts/#{account.id}/agents", params: params, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:payment_required)
        expect(response.body).to include('Account limit exceeded. Please purchase more licenses')
        expect(User.from_email(params[:email])).to be_nil
        expect(account.account_users.count).to eq(account.usage_limits[:agents])
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/agents/bulk_create' do
    let(:emails) { ['test1@example.com', 'test2@example.com', 'test3@example.com'] }
    let(:bulk_create_params) { { emails: emails } }

    context 'when exceeding agent limit' do
      it 'prevents creating agents and returns a payment required status' do
        # Set the limit to be less than the number of emails
        account.update(limits: { agents: 2 })

        expect do
          post "/api/v1/accounts/#{account.id}/agents/bulk_create", params: bulk_create_params, headers: admin.create_new_auth_token
        end.not_to change(User, :count)

        expect(response).to have_http_status(:payment_required)
        expect(response.body).to include('Account limit exceeded. Please purchase more licenses')
      end
    end

    context 'when onboarding step is present in account custom attributes' do
      it 'removes onboarding step from account custom attributes' do
        account.update(custom_attributes: { onboarding_step: 'completed' })

        post "/api/v1/accounts/#{account.id}/agents/bulk_create", params: bulk_create_params, headers: admin.create_new_auth_token

        expect(account.reload.custom_attributes).not_to include('onboarding_step')
      end
    end
  end
end
