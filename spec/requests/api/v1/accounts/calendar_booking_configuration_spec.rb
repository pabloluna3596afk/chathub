require 'rails_helper'

RSpec.describe 'Calendar booking configuration', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true) }
  let(:resource) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let(:offering) { account.calendar_services.create!(name: 'Visit', duration_minutes: 30) }
  let(:base) { "/api/v1/accounts/#{account.id}/integrations" }
  let(:headers) { admin.create_new_auth_token }

  it 'exposes the effective general schedule for an inherited calendar' do
    calendar
    patch "#{base}/calendar_schedules/general", headers: headers,
                                                params: { weekly_intervals: { '1' => [[480, 780], [840, 1080]] } }, as: :json
    expect(response).to have_http_status(:ok)
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: headers, params: { inherit_general: true }, as: :json
    expect(response.parsed_body['payload']['inherits_general']).to be(true)
    get "#{base}/calendar_schedules", headers: headers
    expect(response.parsed_body['general']['weekly_intervals']['1']).to eq([[480, 780], [840, 1080]])
    expect(response.parsed_body['payload'].first['weekly_intervals']['1']).to eq([[480, 780], [840, 1080]])
  end

  it 'rejects malformed inheritance, invalid general hours and non-administrators' do
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: headers,
                                                       params: { inherit_general: true, weekly_intervals: {} }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: headers, params: { inherit_general: 'true' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/calendar_schedules/general", headers: headers, params: { closed_dates: ['not-a-date'] }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/calendar_schedules/general", headers: agent.create_new_auth_token, params: { closed_dates: [] }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'allows an administrator to create resources and services and manage their relationship' do
    calendar
    get "#{base}/calendar_schedules", headers: headers
    expect(response.parsed_body['payload'].first).to include('id' => calendar.id, 'external_id' => calendar.external_id)
    post "#{base}/calendar_resources", headers: headers,
                                       params: { name: 'Doctor', kind: 'external', calendar_connection_calendar_id: calendar.id }, as: :json
    expect(response).to have_http_status(:created)
    id = response.parsed_body['payload']['id']
    post "#{base}/calendar_services", headers: headers,
                                      params: { name: 'Visit', duration_minutes: 30, calendar_resource_ids: [id] }, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body['payload']['calendar_resource_ids']).to eq([id])
    expect(account.calendar_services.sole.calendar_service_resources.sole.account_id).to eq(account.id)
  end

  it 'allows agents to read the catalog but forbids all administrative mutations' do
    agent_headers = agent.create_new_auth_token
    get "#{base}/calendar_resources", headers: agent_headers
    expect(response).to have_http_status(:ok)
    post "#{base}/calendar_resources", headers: agent_headers,
                                       params: { name: 'Doctor', kind: 'external', calendar_connection_calendar_id: calendar.id }, as: :json
    expect(response).to have_http_status(:unauthorized)
    patch "#{base}/calendar_services/#{offering.id}", headers: agent_headers, params: { active: false }, as: :json
    expect(response).to have_http_status(:unauthorized)
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: agent_headers, params: { weekly_intervals: {} }, as: :json
    expect(response).to have_http_status(:unauthorized)
    get "#{base}/calendar_schedules", headers: agent_headers
    expect(response).to have_http_status(:unauthorized)
    delete "#{base}/calendar_resources/#{resource.id}", headers: agent_headers
    expect(response).to have_http_status(:unauthorized)
  end

  it 'soft deletes a resource and reports future appointments without deleting any events' do
    connection.calendar_events.create!(account: account, external_calendar_id: 'main', google_event_id: 'future', calendar_resource: resource,
                                       start_at: 2.days.from_now, end_at: 2.days.from_now + 30.minutes)
    delete "#{base}/calendar_resources/#{resource.id}", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to include('active' => false, 'future_appointments_count' => 1)
    expect(account.calendar_events.count).to eq(1)
  end

  it 'rejects cross-account resource, service, calendar and user relationships' do
    foreign_account = create(:account)
    foreign_connection = create(:calendar_connection, account: foreign_account)
    foreign_calendar = foreign_connection.connection_calendars.create!(account: foreign_account, external_id: 'foreign', is_enabled: true)
    foreign_resource = foreign_account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: foreign_calendar)
    foreign_user = create(:user, account: foreign_account)
    post "#{base}/calendar_resources", headers: headers,
                                       params: { name: 'Other', kind: 'external', calendar_connection_calendar_id: foreign_calendar.id }, as: :json
    expect(response).to have_http_status(:not_found)
    attributes = { name: 'Team', kind: 'team', calendar_connection_calendar_id: calendar.id, user_id: foreign_user.id }
    post "#{base}/calendar_resources", headers: headers, params: attributes, as: :json
    expect(response).to have_http_status(:not_found)
    patch "#{base}/calendar_services/#{offering.id}", headers: headers, params: { calendar_resource_ids: [foreign_resource.id] }, as: :json
    expect(response).to have_http_status(:not_found)
    patch "#{base}/calendar_resources/#{foreign_resource.id}", headers: headers, params: { active: false }, as: :json
    expect(response).to have_http_status(:not_found)
    patch "#{base}/calendar_schedules/#{foreign_calendar.id}", headers: headers, params: { closed_dates: [] }, as: :json
    expect(response).to have_http_status(:not_found)
    get "#{base}/calendar_schedules", headers: headers
    expect(response.parsed_body['payload'].pluck('id')).not_to include(foreign_calendar.id)
  end

  it 'rejects malformed types before model coercion and returns 422' do
    ['30', [30], { minutes: 30 }, nil].each do |duration|
      post "#{base}/calendar_services", headers: headers, params: { name: 'Visit', duration_minutes: duration }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
    patch "#{base}/calendar_resources/#{resource.id}", headers: headers, params: { active: 'false' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/calendar_resources/#{resource.id}oops", headers: headers, params: { active: false }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(resource.reload.active?).to be(true)
    post "#{base}/calendar_services", headers: headers, params: { name: 'Visit', duration_minutes: 30, min_notice_minutes: 10**40 }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: headers,
                                                       params: { weekly_intervals: { '2' => [[540, '600']] } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'accepts minute-based intervals and closed dates without altering the old hours' do
    schedule = { weekly_intervals: { '2' => [[540, 720], [780, 1080]] }, closed_dates: ['2030-01-15'] }
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: headers, params: schedule, as: :json
    expect(response).to have_http_status(:ok)
    expect(calendar.reload).to have_attributes(hour_start: 8, hour_end: 20, weekly_intervals: { '2' => [[540, 720], [780, 1080]] },
                                               closed_dates: ['2030-01-15'])
  end
end
