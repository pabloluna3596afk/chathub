require 'rails_helper'

RSpec.describe 'Calendar service access', type: :request do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let!(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let!(:agent) { create(:user, account: account, role: :agent) }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true) }
  let!(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:offering) { account.calendar_services.create!(name: 'Visit', duration_minutes: 30) }
  let(:headers) { agent.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}/integrations" }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:query) { { calendar_service_id: offering.id, from: '2030-01-15T09:00:00-05:00', to: '2030-01-15T12:00:00-05:00' } }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    offering.calendar_service_resources.create!(account: account, calendar_resource: person)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:free_busy).and_return('main' => [])
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:create_event) do |**attributes|
      { 'id' => SecureRandom.hex(12), 'summary' => attributes[:summary],
        'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
    end
  end

  it 'lets an agent consult service availability' do
    get "#{base}/calendar_availability", headers: headers, params: query
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].first['calendar_resource_id']).to eq(person.id)
  end

  it 'lets an agent reserve with only a service and start time and returns the persisted references' do
    post "#{base}/calendar_connections/events", headers: headers,
                                                params: { calendar_service_id: offering.id, start: '2030-01-15T09:00:00-05:00' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to include('calendar_service_id' => offering.id, 'calendar_resource_id' => person.id,
                                                       'duration_minutes' => 30, 'end' => '2030-01-15T09:30:00-05:00')
  end

  it 'rejects a service from another account in both availability and reservation' do
    foreign = create(:account).calendar_services.create!(name: 'Other', duration_minutes: 30)
    get "#{base}/calendar_availability", headers: headers, params: query.merge(calendar_service_id: foreign.id)
    expect(response).to have_http_status(:not_found)
    post "#{base}/calendar_connections/events", headers: headers,
                                                params: { calendar_service_id: foreign.id, start: '2030-01-15T09:00:00-05:00' }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(client).not_to have_received(:create_event)
  end
end
