require 'rails_helper'

RSpec.describe 'Registration with the default free plan', type: :request do
  let!(:plan) do
    Plan.create!(name: 'Gratis', slug: 'gratis', is_default_trial: true, feature_keys: ['shopify_integration'],
                 monthly_messages: 200, captain_copilot_responses: 0, captain_internal_calls: 0,
                 max_human_agents: 1, max_inboxes: 1, max_emails_per_day: 0)
  end
  let(:user) { User.find_by!(email: 'valentina@registration.local.test') }
  let(:account) { user.accounts.sole }

  before do
    InstallationConfig.find_or_initialize_by(name: 'ENABLE_ACCOUNT_SIGNUP').update!(value: true)
    post '/api/v1/accounts.json', params: {
      account_name: 'New business', user_full_name: 'Valentina', email: 'valentina@registration.local.test',
      password: 'Chathub2026!', locale: 'es'
    }, as: :json
  end

  it 'assigns Gratis without starting a session or consuming the response allowance' do
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq('email' => user.email)
    expect(response.headers['access-token']).to be_nil
    expect(account.plan_id).to eq(plan.id)
    expect(account.usage_limits).to include(agents: 1, inboxes: 1)
    expect(account.usage_limits.dig(:captain, :responses)).to include(total_count: 200, consumed: 0)
  end

  it 'requires email confirmation before signing in' do
    post '/auth/sign_in', params: { email: user.email, password: 'Chathub2026!' }, as: :json
    expect(response).to have_http_status(:unauthorized)

    user.confirm
    post '/auth/sign_in', params: { email: user.email, password: 'Chathub2026!' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.headers['access-token']).to be_present
  end

  it 'keeps Gratis and its response allowance when onboarding finishes' do
    user.confirm
    post '/auth/sign_in', params: { email: user.email, password: 'Chathub2026!' }, as: :json
    headers = response.headers.slice('access-token', 'client', 'uid')

    patch "/api/v1/accounts/#{account.id}/onboarding", headers: headers,
                                                       params: { onboarding_step: 'account_details', business_type: 'services', country: 'EC' },
                                                       as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.custom_attributes['onboarding_step']).to eq('inbox_setup')

    patch "/api/v1/accounts/#{account.id}/onboarding", headers: headers,
                                                       params: { onboarding_step: 'inbox_setup', inbox_setup_result: 'skipped' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.custom_attributes).not_to have_key('onboarding_step')
    expect(account.plan_id).to eq(plan.id)
    expect(account.current_usage_period.responses_consumed).to eq(0)
  end
end
