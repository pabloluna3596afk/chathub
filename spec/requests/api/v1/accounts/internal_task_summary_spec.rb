require 'rails_helper'

RSpec.describe 'Internal task queue totals', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:team) { create(:team, account: account) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/internal_tasks" }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    create(:inbox_member, inbox: conversation.inbox, user: other_agent)
    create(:team_member, team: team, user: agent)
    conversation.internal_tasks.create!(title: 'Mine urgent', created_by: administrator, assigned_to: agent, priority: 'urgent')
    conversation.internal_tasks.create!(title: 'Unclaimed', created_by: administrator)
    conversation.internal_tasks.create!(title: 'Team waiting', created_by: administrator, team: team, status: 'waiting_external')
    conversation.internal_tasks.create!(title: 'Other agent', created_by: administrator, assigned_to: other_agent)
    conversation.internal_tasks.create!(title: 'Mine done', created_by: administrator, assigned_to: agent, status: 'completed')
    conversation.internal_tasks.create!(title: 'Unclaimed cancelled', created_by: administrator, status: 'cancelled')
  end

  filter_cases = [{}, { status: 'completed,cancelled' }, { priority: 'urgent' }, { q: 'absent' },
                  { assigned_to: 'me' }, { unclaimed: 'true' }, { overdue: 'true' }]

  [:administrator, :agent].each do |role|
    context "when signed in as #{role}" do
      let(:user) { public_send(role) }
      let(:headers) { user.create_new_auth_token }
      let(:expected_counts) do
        { 'mine' => role == :agent ? 1 : 0, 'unclaimed' => 2, 'all' => role == :agent ? 3 : 4 }
      end

      filter_cases.each do |filters|
        it "keeps open visible queue totals with #{filters.inspect}" do
          get "#{base_url}/summary", params: filters, headers: headers

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body.fetch('counts')).to eq(expected_counts)
          expect(response.parsed_body.fetch('open_mine')).to eq(expected_counts.fetch('mine'))
        end
      end

      it 'keeps queue totals when filtering by team and returns only the matching results' do
        get "#{base_url}/summary", params: { team_id: team.id.to_s }, headers: headers

        expect(response.parsed_body.fetch('counts')).to eq(expected_counts)
        expect(response.parsed_body.fetch('groups').values.sum).to eq(1)
      end

      it 'keeps filtered totals separate, including closed tasks' do
        get "#{base_url}/summary", params: { status: 'completed,cancelled' }, headers: headers

        expect(response.parsed_body.fetch('groups').values.sum).to eq(2)

        get base_url, params: { status: 'completed,cancelled', page: 1 }, headers: headers

        expect(response.headers.fetch('X-Total-Count')).to eq(2)
        expect(response.parsed_body.pluck('status')).to contain_exactly('completed', 'cancelled')
      end
    end
  end

  it 'excludes a task from every counter after inbox access is removed' do
    headers = agent.create_new_auth_token
    conversation.inbox.inbox_members.where(user: agent).destroy_all

    get "#{base_url}/summary", params: { q: 'Mine' }, headers: headers

    expect(response.parsed_body.fetch('counts')).to eq('mine' => 0, 'unclaimed' => 0, 'all' => 0)
    expect(response.parsed_body.fetch('open_mine')).to eq(0)
    expect(response.parsed_body.fetch('groups')).to eq({})
  end

  [nil, 'Etc/UTC', 'America/Mexico_City', 'Europe/Madrid'].each do |zone|
    it "uses the account day around Ecuador midnight with timezone #{zone.inspect}" do
      account.update!(reporting_timezone: zone) if zone
      travel_to(Time.utc(2026, 12, 29, 4, 55)) do
        conversation.internal_tasks.open.each { |task| task.update!(status: 'completed') }
        conversation.internal_tasks.create!(title: 'Just overdue', created_by: administrator, due_at: 1.minute.ago)
        conversation.internal_tasks.create!(title: 'Before Ecuador midnight', created_by: administrator, due_at: 4.minutes.from_now)
        conversation.internal_tasks.create!(title: 'After Ecuador midnight', created_by: administrator, due_at: 6.minutes.from_now)

        get "#{base_url}/summary", headers: administrator.create_new_auth_token

        expect(response).to have_http_status(:ok)
        expected = zone.nil? ? { 'overdue' => 1, 'today' => 1, 'upcoming' => 1 } : { 'overdue' => 1, 'today' => 2 }
        expect(response.parsed_body.fetch('groups')).to eq(expected)
        expect(response.parsed_body.fetch('timezone')).to eq(zone || 'America/Guayaquil')
      end
    end
  end
end
