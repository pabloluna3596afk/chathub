require 'rails_helper'

RSpec.describe 'Account timezone', type: :request do
  before do
    allow(GlobalConfigService).to receive(:account_signup_enabled?).and_return(true)
    allow(Account::SignUpEmailValidationService).to receive(:new).and_return(instance_double(Account::SignUpEmailValidationService, perform: true))
  end

  valid_zones = %w[America/Guayaquil America/Mexico_City Europe/Madrid UTC]
  invalid_zones = ['Invalid/Zone', '', 5, [], { value: 'UTC' }, nil]

  %w[v1 v2].each do |version|
    describe "POST /api/#{version}/accounts" do
      valid_zones.each do |zone|
        it "persists #{zone} in the existing account setting" do
          post "/api/#{version}/accounts", params: {
            account_name: 'Timezone', user_full_name: 'Timezone User', email: 'timezone@example.test', password: 'Password123!', timezone: zone
          }, as: :json
          expect(response).to have_http_status(:ok)
          expect(Account.last.reload.reporting_timezone).to eq(zone)
        end
      end

      invalid_zones.each do |zone|
        it "rejects #{zone.inspect} without creating an account" do
          expect do
            post "/api/#{version}/accounts", params: {
              account_name: 'Timezone', user_full_name: 'Timezone User', email: 'timezone@example.test', password: 'Password123!', timezone: zone
            }, as: :json
          end.not_to change(Account, :count)
          expect(response).to have_http_status(:unprocessable_entity)
        end
      end
    end
  end

  describe 'onboarding' do
    let(:account) { create(:account, custom_attributes: { onboarding_step: 'account_details', onboarding_version: 2 }) }
    let(:user) { create(:user, account: account, role: :administrator) }

    it 'updates the same setting used by tasks and calendars without a second attribute' do
      patch "/api/v1/accounts/#{account.id}/onboarding", headers: user.create_new_auth_token,
                                                         params: { onboarding_step: 'account_details', timezone: 'Europe/Madrid' }, as: :json
      expect(response).to have_http_status(:ok)
      expect(account.reload.reporting_timezone).to eq('Europe/Madrid')
      expect(account.custom_attributes).not_to have_key('timezone')
    end

    it 'rejects an invalid zone before advancing onboarding' do
      patch "/api/v1/accounts/#{account.id}/onboarding", headers: user.create_new_auth_token,
                                                         params: { onboarding_step: 'account_details', timezone: 5 }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.reload.custom_attributes['onboarding_step']).to eq('account_details')
    end
  end
end
