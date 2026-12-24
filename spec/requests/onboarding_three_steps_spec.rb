require 'rails_helper'

RSpec.describe 'Three-step registration', type: :request do
  let(:account) { create(:account, custom_attributes: { 'onboarding_version' => 2, 'onboarding_step' => 'account_details' }) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/onboarding" }

  before do
    account.enable_features!('captain_integration', 'captain_integration_v2')
  end

  it 'completes business, assistant and channel steps with one existing assistant and the same plan' do
    assistant = account.captain_assistants.sole
    plan_id = account.plan_id
    patch url, headers: headers, params: { onboarding_step: 'account_details', name: 'Valentina', business_type: 'appointments', country: 'EC' },
               as: :json
    expect(account.reload.custom_attributes['onboarding_step']).to eq('assistant')
    expect(assistant.reload.name).to eq('Asistente de Valentina')

    post "#{url}/assistant", headers: headers,
                             params: { name: assistant.name, goal: 'Responder dudas. Pedir datos.', tone: 'friendly',
                                       tasks: %w[questions requests], details: '' }, as: :json
    expect(response.parsed_body.dig('assistant', 'id')).to eq(assistant.id)
    expect(assistant.reload.config.dig('onboarding', 'tasks')).to eq(%w[questions requests])

    patch url, headers: headers, params: { onboarding_step: 'assistant' }, as: :json
    patch url, headers: headers, params: { onboarding_step: 'inbox_setup', inbox_setup_result: 'skipped' }, as: :json
    expect(account.reload.custom_attributes).not_to have_key('onboarding_step')
    expect(account.plan_id).to eq(plan_id)
    expect(account.captain_assistants.pluck(:id)).to eq([assistant.id])
  end

  it 'skips Captain when the account does not include it, including a legacy assistant cursor' do
    account.disable_features!('captain_integration', 'captain_integration_v2')
    patch url, headers: headers, params: { onboarding_step: 'account_details', name: 'Sin Captain', business_type: 'commerce' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.custom_attributes['onboarding_step']).to eq('inbox_setup')

    account.update!(custom_attributes: account.custom_attributes.merge('onboarding_step' => 'assistant'))
    get "#{url}/assistant", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('available' => false, 'assistant' => nil)
    patch url, headers: headers, params: { onboarding_step: 'assistant' }, as: :json
    expect(account.reload.custom_attributes['onboarding_step']).to eq('inbox_setup')
  end

  it 'allows going back to change business details while preserving a custom assistant name' do
    assistant = account.captain_assistants.sole
    assistant.update!(name: 'Valentina')
    account.update!(custom_attributes: account.custom_attributes.merge('onboarding_step' => 'inbox_setup'))
    patch url, headers: headers, params: { onboarding_step: 'account_details', review: true, name: 'Negocio nuevo', business_type: 'services' },
               as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.name).to eq('Negocio nuevo')
    expect(account.custom_attributes['onboarding_step']).to eq('assistant')
    expect(assistant.reload.name).to eq('Valentina')
  end

  it 'keeps completed registration closed when old browser requests are replayed' do
    account.update!(custom_attributes: { 'onboarding_version' => 2 })
    %w[account_details assistant inbox_setup].each do |step|
      patch url, headers: headers, params: { onboarding_step: step, name: 'Replay', business_type: 'other', inbox_setup_result: 'skipped' }, as: :json
      expect(response).to have_http_status(:ok)
      expect(account.reload.custom_attributes).not_to have_key('onboarding_step')
    end
  end

  it 'connects a website through the existing inbox API and assigns its owner when registration finishes' do
    account.update!(custom_attributes: account.custom_attributes.merge('onboarding_step' => 'inbox_setup'))
    post "/api/v1/accounts/#{account.id}/inboxes", headers: headers,
                                                   params: { name: account.name,
                                                             channel: { type: 'web_widget', website_url: 'https://example.test' } },
                                                   as: :json
    expect(response).to have_http_status(:success)
    inbox = account.inboxes.sole
    expect(inbox.channel.website_url).to eq('https://example.test')
    patch url, headers: headers, params: { onboarding_step: 'inbox_setup', inbox_setup_result: 'skipped' }, as: :json
    expect(account.reload.custom_attributes).not_to have_key('onboarding_step')
    expect(inbox.reload.members).to contain_exactly(admin)
  end
end
