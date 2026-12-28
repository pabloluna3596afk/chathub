require 'rails_helper'

RSpec.describe 'Appointment setup', type: :request do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:path) { "/api/v1/accounts/#{account.id}/integrations/calendar_setup" }

  it 'creates editable services once and never prepares or submits templates' do
    expect { post path, params: { business_type: 'clinic' }, headers: admin.create_new_auth_token, as: :json }
      .to change(CalendarService, :count).by(3)
    expect(response).to have_http_status(:ok)
    expect(account.calendar_services.pluck(:name)).to match_array(%w[Consulta Tratamiento Control])
    expect { post path, params: { business_type: 'clinic' }, headers: admin.create_new_auth_token, as: :json }
      .not_to change(CalendarService, :count)
    expect(account.whatsapp_template_drafts).to be_empty
    expect(WhatsappTemplateSubmission.where(account: account)).to be_empty
  end

  it 'allows starting blank and resuming from persisted state' do
    post path, params: { business_type: 'blank' }, headers: admin.create_new_auth_token, as: :json
    get path, headers: admin.create_new_auth_token
    expect(response.parsed_body).to eq('business_type' => 'blank')
    expect(account.calendar_services).to be_empty
  end

  it 'rejects an unknown business and non-administrators' do
    post path, params: { business_type: ['clinic'] }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    agent = create(:user, account: account, role: :agent)
    post path, params: { business_type: 'clinic' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(account.calendar_services).to be_empty
  end
end
