require 'rails_helper'

RSpec.describe 'Calendar collaborators', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true) }
  let(:base) { "/api/v1/accounts/#{account.id}/integrations" }

  it 'saves collaborators without changing schedules or resources' do
    hours = calendar.attributes.slice('weekly_intervals', 'closed_dates', 'working_days', 'hour_start', 'hour_end')
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: admin.create_new_auth_token,
                                                       params: { all_team_access: false, member_ids: [agent.id] }, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to include('all_team_access' => false, 'member_ids' => [agent.id])
    expect(calendar.reload.attributes.slice(*hours.keys)).to eq(hours)
    expect(calendar.calendar_members.sole.account_id).to eq(account.id)
  end

  it 'rejects malformed IDs, duplicate IDs and members of another account' do
    [[agent.id.to_s], [agent.id, agent.id], [create(:user).id]].each do |ids|
      patch "#{base}/calendar_schedules/#{calendar.id}", headers: admin.create_new_auth_token,
                                                         params: { all_team_access: false, member_ids: ids }, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(calendar.reload.all_team_access).to be(true)
    end
  end

  it 'rejects a non-admin changing access' do
    patch "#{base}/calendar_schedules/#{calendar.id}", headers: agent.create_new_auth_token,
                                                       params: { all_team_access: false }, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(calendar.reload.all_team_access).to be(true)
  end

  it 'filters the resource and service catalog for agents without access' do
    resource = account.calendar_resources.create!(name: 'Private', kind: 'external', calendar_connection_calendar: calendar)
    service = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
    service.calendar_service_resources.create!(account: account, calendar_resource: resource)
    calendar.update!(all_team_access: false)
    headers = agent.create_new_auth_token
    get "#{base}/calendar_resources", headers: headers
    expect(response.parsed_body['payload']).to be_empty
    get "#{base}/calendar_services", headers: headers
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'hides services whose room is restricted and preserves incomplete setup diagnostics' do
    room_calendar = connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true, all_team_access: false)
    person = account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar)
    room = account.calendar_resources.create!(name: 'Room', kind: 'place', calendar_connection_calendar: room_calendar)
    complete = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
    incomplete = account.calendar_services.create!(name: 'Needs setup', duration_minutes: 30)
    [person, room].each { |resource| complete.calendar_service_resources.create!(account: account, calendar_resource: resource) }
    get "#{base}/calendar_services", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].pluck('id')).to eq([incomplete.id])
  end
end
