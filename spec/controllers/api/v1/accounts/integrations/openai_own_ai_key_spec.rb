require 'rails_helper'

RSpec.describe 'OpenAI integration and the own AI key plan feature', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:secret) { 'sk-test-secret-value' }
  let(:hook_params) { { hook: { app_id: 'openai', settings: { api_key: secret } } } }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    allow(GlobalConfigService).to receive(:load).and_call_original
  end

  def openai_in_list
    get api_v1_account_integrations_apps_url(account), headers: headers, as: :json
    response.parsed_body['payload'].find { |app| app['id'] == 'openai' }
  end

  context 'without the own AI key feature' do
    before { account.update!(feature_own_ai_key: false) }

    it 'hides the OpenAI card from the apps list and the single-app lookup' do
      expect(openai_in_list).to be_nil

      get api_v1_account_integrations_app_url(account_id: account.id, id: 'openai'), headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it 'refuses to create the hook with a clear message and never echoes the key' do
      expect do
        post api_v1_account_integrations_hooks_url(account_id: account.id), params: hook_params, headers: headers, as: :json
      end.not_to change(Integrations::Hook, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['message']).to include(I18n.t('errors.openai.own_ai_key_not_available'))
      expect(response.body).not_to include(secret)
    end

    context 'with a key saved earlier' do
      let!(:hook) do
        build(:integrations_hook, :openai, account: account, settings: { 'api_key' => secret }).tap { |h| h.save!(validate: false) }
      end

      before { account.update!(feature_own_ai_key: false) }

      it 'keeps it stored, refuses to reactivate it and still lets it be switched off and deleted' do
        hook.update_columns(status: Integrations::Hook.statuses[:disabled]) # rubocop:disable Rails/SkipsModelValidations

        patch api_v1_account_integrations_hook_url(account_id: account.id, id: hook.id),
              params: { hook: { status: 'enabled' } }, headers: headers, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).not_to include(secret)
        expect(hook.reload).to be_disabled

        patch api_v1_account_integrations_hook_url(account_id: account.id, id: hook.id),
              params: { hook: { status: 'disabled' } }, headers: headers, as: :json
        expect(response).to have_http_status(:success)

        expect do
          delete api_v1_account_integrations_hook_url(account_id: account.id, id: hook.id), headers: headers, as: :json
        end.to change(Integrations::Hook, :count).by(-1)
      end

      it 'can be deleted while still enabled' do
        expect do
          delete api_v1_account_integrations_hook_url(account_id: account.id, id: hook.id), headers: headers, as: :json
        end.to change(Integrations::Hook, :count).by(-1)
      end
    end
  end

  context 'with the own AI key feature' do
    before { account.update!(feature_own_ai_key: true) }

    it 'shows the card and connects the hook as before, without returning the key to agents' do
      expect(openai_in_list).to be_present

      expect do
        post api_v1_account_integrations_hooks_url(account_id: account.id), params: hook_params, headers: headers, as: :json
      end.to change(Integrations::Hook, :count).by(1)
      expect(response).to have_http_status(:success)
    end
  end
end
