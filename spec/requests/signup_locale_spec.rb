require 'rails_helper'

RSpec.describe 'Registration confirmation language', type: :request do
  include ActiveJob::TestHelper

  it 'keeps the registration locale in the account and queued confirmation email' do
    with_modified_env ENABLE_ACCOUNT_SIGNUP: 'true' do
      post '/api/v1/accounts.json', params: {
        account_name: 'Registro idioma', user_full_name: 'Valentina', email: 'valentina@registro.local.test',
        password: 'Chathub2026!', locale: 'es'
      }, as: :json

      expect(response).to have_http_status(:ok)
      account = User.find_by!(email: 'valentina@registro.local.test').accounts.sole
      expect(account.locale).to eq('es')
      confirmation = enqueued_jobs.find { |job| job[:args].include?('confirmation_instructions') }
      expect(confirmation.fetch('locale')).to eq('es')
      expect(confirmation[:args].last.dig('params', 'account', '_aj_globalid')).to eq(account.to_global_id.to_s)
    end
  end
end
