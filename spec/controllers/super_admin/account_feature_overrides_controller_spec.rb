require 'rails_helper'

RSpec.describe 'Super Admin account feature overrides', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:plan) { Plan.create!(name: 'Feature plan', slug: 'feature-plan', feature_keys: ['automations']) }
  let(:account) { create(:account, plan: plan) }

  before { sign_in(super_admin, scope: :super_admin) }

  it 'creates an account-scoped feature exception with reason and expiry' do
    post "/super_admin/accounts/#{account.id}/feature_override", params: {
      feature_key: 'automations', enabled: 'false', reason: 'Customer request', expires_at: 1.day.from_now.to_date.iso8601
    }

    expect(response).to have_http_status(:redirect)
    expect(account.account_feature_overrides.sole).to have_attributes(
      enabled: false, reason: 'Customer request', created_by_id: super_admin.id
    )
  end

  it 'rejects unknown features and malformed enabled values' do
    post "/super_admin/accounts/#{account.id}/feature_override", params: {
      feature_key: 'unknown', enabled: 'true', reason: 'Invalid key'
    }
    expect(response).to have_http_status(:unprocessable_entity)

    post "/super_admin/accounts/#{account.id}/feature_override", params: {
      feature_key: 'automations', enabled: 'yes', reason: 'Invalid value'
    }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'deletes only the exception belonging to the requested account' do
    other_account = create(:account, plan: plan)
    override = AccountFeatureOverride.create!(account: other_account, created_by: super_admin,
                                              feature_key: 'automations', enabled: false, reason: 'Scoped', expires_at: 1.day.from_now)

    delete "/super_admin/accounts/#{account.id}/feature_override", params: { feature_key: 'automations' }

    expect(response).to have_http_status(:not_found)
    expect(override.reload).to be_present
  end

  it 'rejects missing, invalid and past expiration dates with a Spanish form error' do
    I18n.with_locale(:es) do
      [nil, 'not-a-date', 1.day.ago.to_date.iso8601].each do |expires_at|
        post "/super_admin/accounts/#{account.id}/feature_override", params: {
          feature_key: 'automations', enabled: 'false', reason: 'Customer request', expires_at: expires_at
        }

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).to include('Selecciona una fecha de vencimiento futura.')
        expect(Nokogiri::HTML(response.body).at_css('#panel-features')['hidden']).to be_nil
        expect(account.account_feature_overrides).to be_empty
      end
    end
  end

  it 'requires a future date in the Super Admin form' do
    get "/super_admin/accounts/#{account.id}", params: { locale: 'es' }

    input = Nokogiri::HTML(response.body).at_css('#override_automations_expires_at')
    expect(input['required']).to be_present
    expect(Date.iso8601(input['min'])).to eq(Date.current + 1.day)
  end
end
