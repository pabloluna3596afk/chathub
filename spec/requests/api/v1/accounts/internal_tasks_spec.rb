require 'rails_helper'

RSpec.describe 'Internal task assignments', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:other_account) { create(:account) }
  let(:external_agent) { create(:user, account: other_account) }
  let(:external_team) { create(:team, account: other_account) }
  let(:agent) { create(:user, account: account) }
  let(:team) { create(:team, account: account) }
  let(:task) { conversation.internal_tasks.create!(title: 'Call the customer', created_by: administrator) }
  let(:create_url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/internal_tasks" }
  let(:update_url) { "/api/v1/accounts/#{account.id}/internal_tasks/#{task.id}" }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  describe 'GET /internal_tasks?contact_id' do
    it 'filters exactly across conversations and returns the server total' do
      task
      second = create(:conversation, account: account, contact: conversation.contact)
      second.internal_tasks.create!(title: 'Second chat', created_by: administrator)
      unrelated = create(:conversation, account: account)
      unrelated.internal_tasks.create!(title: 'Unrelated', created_by: administrator)

      get "/api/v1/accounts/#{account.id}/internal_tasks", params: { contact_id: conversation.contact_id.to_s, page: '1' },
                                                           headers: administrator.create_new_auth_token

      expect(response).to have_http_status(:ok)
      expect(response.headers['X-Total-Count']).to eq(2)
      expect(response.parsed_body.pluck('title')).to contain_exactly('Call the customer', 'Second chat')
    end

    it 'excludes a matching task when its conversation is inaccessible' do
      task
      second = create(:conversation, account: account, contact: conversation.contact)
      second.internal_tasks.create!(title: 'Inaccessible', created_by: administrator, assigned_to: agent)

      get "/api/v1/accounts/#{account.id}/internal_tasks", params: { contact_id: conversation.contact_id.to_s, page: '1' },
                                                           headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.pluck('id')).to eq([task.id])
    end

    it 'rejects a contact from another account' do
      external = create(:contact, account: other_account)
      get "/api/v1/accounts/#{account.id}/internal_tasks", params: { contact_id: external.id.to_s },
                                                           headers: administrator.create_new_auth_token
      expect(response).to have_http_status(:not_found)
    end

    ['0', '-1', '1,2', 'name', '', ['1']].each do |value|
      it "rejects a malformed contact filter #{value.inspect}" do
        get "/api/v1/accounts/#{account.id}/internal_tasks", params: { contact_id: value },
                                                             headers: administrator.create_new_auth_token
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end

  describe 'POST /internal_tasks' do
    it 'rejects an assignee from another account without creating a task' do
      headers = administrator.create_new_auth_token
      params = { internal_task: { title: 'Call the customer', assigned_to_id: external_agent.id } }

      expect { post create_url, params: params, headers: headers, as: :json }.not_to change(InternalTask, :count)

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'rejects a team from another account without creating a task' do
      headers = administrator.create_new_auth_token
      params = { internal_task: { title: 'Call the customer', team_id: external_team.id } }

      expect { post create_url, params: params, headers: headers, as: :json }.not_to change(InternalTask, :count)

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'accepts an assignee and team from the conversation account' do
      post create_url,
           params: { internal_task: { title: 'Call the customer', assigned_to_id: agent.id, team_id: team.id } },
           headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(conversation.internal_tasks.last).to have_attributes(assigned_to_id: agent.id, team_id: team.id)
    end

    it 'accepts a shared agent who also belongs to the conversation account' do
      create(:account_user, account: account, user: external_agent)
      create(:inbox_member, inbox: conversation.inbox, user: external_agent)

      post create_url, params: { internal_task: { title: 'Call the customer', assigned_to_id: external_agent.id } },
                       headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(conversation.internal_tasks.last.assigned_to).to eq(external_agent)
    end

    it 'rejects a template default team from another account without creating a task' do
      template = TaskTemplate.create!(account: account, key: 'callback', title: 'Call the customer', default_team: external_team)
      headers = administrator.create_new_auth_token
      params = { internal_task: { task_template_id: template.id } }

      expect { post create_url, params: params, headers: headers, as: :json }.not_to change(InternalTask, :count)

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe 'PATCH /internal_tasks/:id' do
    it 'allows completing a historical task after its assignee leaves the account' do
      task.update!(assigned_to: agent)
      agent.account_users.find_by!(account: account).destroy!

      patch update_url, params: { internal_task: { status: 'completed' } }, headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(task.reload).to have_attributes(status: 'completed', assigned_to_id: agent.id)
    end

    it 'rejects an assignee from another account and preserves the task' do
      patch update_url, params: { internal_task: { assigned_to_id: external_agent.id, title: 'Changed' } },
                        headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(task.reload).to have_attributes(assigned_to_id: nil, title: 'Call the customer')
    end

    it 'rejects a team from another account and preserves the task' do
      patch update_url, params: { internal_task: { team_id: external_team.id, title: 'Changed' } },
                        headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(task.reload).to have_attributes(team_id: nil, title: 'Call the customer')
    end

    it 'allows assigning and clearing a local agent and team' do
      headers = administrator.create_new_auth_token
      patch update_url, params: { internal_task: { assigned_to_id: agent.id, team_id: team.id } }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(task.reload).to have_attributes(assigned_to_id: agent.id, team_id: team.id)

      patch update_url, params: { internal_task: { assigned_to_id: nil, team_id: nil } }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(task.reload).to have_attributes(assigned_to_id: nil, team_id: nil)
    end
  end
end
