require 'rails_helper'
require 'base64'

RSpec.describe 'Enterprise Accounts API', type: :request do
  describe 'POST /api/v1/accounts' do
    let(:email) { Faker::Internet.email }
    let(:user_full_name) { Faker::Name.name_with_middle }
    let(:first_touch_cookie) { Base64.urlsafe_encode64({ source: 'reddit', source_type: 'paid_social' }.to_json, padding: false) }
    let(:last_touch_cookie) { Base64.urlsafe_encode64({ source: 'github', source_type: 'referral' }.to_json, padding: false) }
    let(:attribution_cookie_header) do
      {
        'Cookie' => [
          "#{Internal::Accounts::MarketingAttributionService::FIRST_TOUCH_COOKIE}=#{first_touch_cookie}",
          "#{Internal::Accounts::MarketingAttributionService::LAST_TOUCH_COOKIE}=#{last_touch_cookie}"
        ].join('; ')
      }
    end

    before do
      InstallationConfig.find_or_initialize_by(name: 'ENABLE_ACCOUNT_SIGNUP').update!(value: true)
      GlobalConfig.clear_cache
      allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(true)
    end

    after { GlobalConfig.clear_cache }

    it 'records marketing attribution for unauthenticated signup requests' do
      account_builder = double
      account = create(:account)
      user = create(:user, email: email, account: account, name: user_full_name)

      allow(AccountBuilder).to receive(:new).and_return(account_builder)
      allow(account_builder).to receive(:perform).and_return([user, account])

      with_modified_env ENABLE_ACCOUNT_SIGNUP: 'true' do
        post api_v1_accounts_url,
             params: {
               account_name: 'test',
               email: email,
               user: nil,
               locale: nil,
               user_full_name: user_full_name,
               password: 'Password1!'
             },
             headers: attribution_cookie_header,
             as: :json
      end

      attribution = account.reload.internal_attributes['marketing_attribution']
      expect(attribution['captured_from']).to eq('cookie')
      expect(attribution['first_touch']).to include('source' => 'reddit', 'source_type' => 'paid_social')
      expect(attribution['last_touch']).to include('source' => 'github', 'source_type' => 'referral')
    end

    it 'does not record marketing attribution for authenticated add-workspace requests' do
      existing_user = create(:user, password: 'Password1!')

      with_modified_env ENABLE_ACCOUNT_SIGNUP: 'true' do
        post api_v1_accounts_url,
             params: { account_name: 'Second Account', email: existing_user.email,
                       user_full_name: existing_user.name, password: 'Password1!' },
             headers: existing_user.create_new_auth_token.merge(attribution_cookie_header),
             as: :json
      end

      account = Account.find(response.parsed_body.dig('data', 'account_id'))
      expect(account.internal_attributes).not_to include('marketing_attribution')
    end
  end

  describe 'GET /api/v1/accounts/{account.id}' do
    let(:account) { create(:account) }
    let(:admin) { create(:user, account: account, role: :administrator) }

    before do
      Redis::Alfred.set(Redis::Alfred::LATEST_CHATWOOT_VERSION, '4.16.1')
    end

    it 'hides the latest chatwoot version on cloud' do
      allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(true)

      get "/api/v1/accounts/#{account.id}",
          headers: admin.create_new_auth_token,
          as: :json

      expect(response.parsed_body['latest_chatwoot_version']).to be_nil
    end

    it 'exposes the latest chatwoot version on self-hosted enterprise' do
      allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(false)

      get "/api/v1/accounts/#{account.id}",
          headers: admin.create_new_auth_token,
          as: :json

      expect(response.parsed_body['latest_chatwoot_version']).to eq('4.16.1')
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}' do
    let(:account) { create(:account) }
    let(:admin) { create(:user, account: account, role: :administrator) }

    context 'with label suggestion mode' do
      before { account.enable_features!('captain_integration') }

      %w[ready all off].each do |mode|
        it "lets an administrator save #{mode}" do
          patch "/api/v1/accounts/#{account.id}", params: { label_suggestion_mode: mode }, headers: admin.create_new_auth_token, as: :json

          expect(response).to have_http_status(:ok)
          expect(account.reload.label_suggestion_mode).to eq(mode)
          expect(response.parsed_body.dig('settings', 'label_suggestion_mode')).to eq(mode)
        end
      end

      it 'does not let an agent activate suggestions' do
        agent = create(:user, account: account, role: :agent)

        patch "/api/v1/accounts/#{account.id}", params: { label_suggestion_mode: 'all' }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(account.reload.label_suggestion_mode).to eq('off')
      end

      it 'rejects an unknown mode without saving it' do
        patch "/api/v1/accounts/#{account.id}", params: { label_suggestion_mode: 'automatic' }, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(account.reload.label_suggestion_mode).to eq('off')
      end

      it 'does not let an administrator change another account' do
        other_account = create(:account)

        patch "/api/v1/accounts/#{other_account.id}", params: { label_suggestion_mode: 'all' }, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:not_found)
        expect(other_account.reload.label_suggestion_mode).to eq('off')
      end
    end

    context 'with Copilot settings' do
      let(:copilot) do
        { show_on_home: false, assistant_id: 2 }
      end

      it 'saves the Copilot settings for an administrator' do
        patch "/api/v1/accounts/#{account.id}", params: { copilot: copilot }, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:success)
        expect(account.reload.settings['copilot']).to eq(copilot.deep_stringify_keys)
      end

      it 'keeps the saved assistant when only the home screen switch is sent' do
        headers = admin.create_new_auth_token
        patch "/api/v1/accounts/#{account.id}", params: { copilot: copilot }, headers: headers, as: :json
        patch "/api/v1/accounts/#{account.id}", params: { copilot: { show_on_home: true } }, headers: headers, as: :json

        expect(response).to have_http_status(:success)
        expect(account.reload.settings['copilot']).to eq(copilot.merge(show_on_home: true).deep_stringify_keys)
      end

      it 'saves null when the administrator turns every assistant off' do
        headers = admin.create_new_auth_token
        patch "/api/v1/accounts/#{account.id}", params: { copilot: copilot }, headers: headers, as: :json
        patch "/api/v1/accounts/#{account.id}", params: { copilot: { assistant_id: nil } }, headers: headers, as: :json

        expect(response).to have_http_status(:success)
        expect(account.reload.settings['copilot']).to eq('show_on_home' => false, 'assistant_id' => nil)
      end

      it 'rejects values the schema does not allow and leaves the saved settings unchanged' do
        account.update!(settings: account.settings.merge('copilot' => copilot.deep_stringify_keys))
        invalid_values = [
          { show_on_home: 5 }, { show_on_home: '' }, { assistant_id: '1' }, { assistant_id: '' }, { assistant_id: true }
        ]

        invalid_values.each do |invalid|
          patch "/api/v1/accounts/#{account.id}", params: { copilot: invalid }, headers: admin.create_new_auth_token, as: :json

          expect(response).to have_http_status(:unprocessable_entity)
        end
        expect(account.reload.settings['copilot']).to eq(copilot.deep_stringify_keys)
      end

      it 'drops keys and shapes it does not permit and leaves the saved settings unchanged' do
        account.update!(settings: account.settings.merge('copilot' => copilot.deep_stringify_keys))
        dropped_values = [
          { model: 'gpt' }, { show_on_home: [true] }, { show_on_home: { a: 1 } }, { assistant_id: [1] }, { assistant_id: { a: 1 } }
        ]

        dropped_values.each do |value|
          patch "/api/v1/accounts/#{account.id}", params: { copilot: value }, headers: admin.create_new_auth_token, as: :json

          expect(response).to have_http_status(:success)
        end
        expect(account.reload.settings['copilot']).to eq(copilot.deep_stringify_keys)
      end

      it 'does not let an agent change them' do
        agent = create(:user, account: account, role: :agent)

        patch "/api/v1/accounts/#{account.id}", params: { copilot: copilot }, headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(account.reload.settings['copilot']).to be_nil
      end
    end
  end
end
