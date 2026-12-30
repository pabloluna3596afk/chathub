require 'rails_helper'

RSpec.describe 'Calendar resource catalog privacy', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:person) do
    account.calendar_resources.create!(name: 'Dr. León', kind: 'external', calendar_connection_calendar: calendar,
                                       phone_number: '+593999123456', email: 'leon@example.test')
  end
  let!(:inactive) { account.calendar_resources.create!(name: 'Inactive', kind: 'external', calendar_connection_calendar: calendar, active: false) }
  let(:service) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 30) }

  it 'F-CIT-03 gives an agent only the active operational allowlist, without private contact or counts' do
    service.calendar_service_resources.create!(account: account, calendar_resource: person)
    get "/api/v1/accounts/#{account.id}/integrations/calendar_resources", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to eq([
                                                    { 'id' => person.id, 'name' => 'Dr. León', 'kind' => 'external', 'active' => true,
                                                      'calendar_service_ids' => [service.id] }
                                                  ])
  end

  it 'includes the available team photo without exposing contact details or membership identifiers' do
    person.update!(kind: 'team', user: agent)
    agent.avatar.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
    get "/api/v1/accounts/#{account.id}/integrations/calendar_resources", headers: agent.create_new_auth_token
    data = response.parsed_body['payload'].sole
    expect(data.keys.sort).to eq(%w[active calendar_service_ids id kind name thumbnail])
    expect(data['thumbnail']).to eq(agent.reload.avatar_url)
  end

  it 'keeps contact information, inactive resources and counts available to administrators' do
    get "/api/v1/accounts/#{account.id}/integrations/calendar_resources", headers: admin.create_new_auth_token
    expect(response.parsed_body['payload'].pluck('id')).to include(inactive.id)
    expect(response.parsed_body['payload'].find { |item| item['id'] == person.id })
      .to include('phone_number' => '+593999123456', 'email' => 'leon@example.test', 'future_appointments_count' => 0)
  end

  it 'F-CIT-03 does not expose administrative counts or inactive entries through the service catalog' do
    [person, inactive].each { |resource| service.calendar_service_resources.create!(account: account, calendar_resource: resource) }
    inactive_service = account.calendar_services.create!(name: 'Inactive service', duration_minutes: 30, active: false)
    get "/api/v1/accounts/#{account.id}/integrations/calendar_services", headers: agent.create_new_auth_token
    entries = response.parsed_body['payload']
    expect(entries.first).not_to have_key('future_appointments_count')
    expect(entries.pluck('id')).to eq([service.id])
    expect(entries.first['calendar_resource_ids']).to eq([person.id])
    get "/api/v1/accounts/#{account.id}/integrations/calendar_services", headers: admin.create_new_auth_token
    expect(response.parsed_body['payload'].pluck('id')).to include(inactive_service.id)
    expect(response.parsed_body['payload'].first).to include('future_appointments_count' => 0)
  end
end
