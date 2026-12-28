require 'rails_helper'

RSpec.describe 'Internal task lifecycle', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:task) { conversation.internal_tasks.create!(title: 'Call customer', created_by: administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/internal_tasks/#{task.id}" }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  it 'lets an agent claim the open pool without first gaining update permissions' do
    post "#{url}/claim", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload.assigned_to).to eq(agent)
    expect(task.claimed_at).to be_present
  end

  it 'does not let another agent take a task owned by someone else' do
    task.update!(assigned_to: administrator)

    post "#{url}/claim", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(task.reload.assigned_to).to eq(administrator)
  end

  it 'does not let an agent claim another team pool' do
    task.update!(team: create(:team, account: account))

    post "#{url}/claim", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(task.reload.assigned_to).to be_nil
  end

  it 'completes without optional metadata and keeps the existing task data' do
    task.update!(metadata: { order_number: '123' })

    post "#{url}/complete", headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload).to have_attributes(status: 'completed', metadata: { 'order_number' => '123' })
    expect(task.completed_at).to be_present
  end

  it 'merges completion metadata and records the comment' do
    task.update!(metadata: { order_number: '123' })

    post "#{url}/complete", params: { metadata: { confirmed: true }, comment: 'Confirmed' },
                            headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload.metadata).to eq('order_number' => '123', 'confirmed' => true)
    expect(task.events.where(event_type: 'comment').last.metadata).to eq('comment' => 'Confirmed')
  end

  it 'rejects malformed completion metadata without modifying the task' do
    post "#{url}/complete", params: { metadata: [] }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(task.reload.status).to eq('pending')
  end

  it 'sets the closing date through the generic update and clears it on reopening' do
    headers = administrator.create_new_auth_token
    patch url, params: { internal_task: { status: 'completed' } }, headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload.completed_at).to be_present

    patch url, params: { internal_task: { status: 'pending' } }, headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload.completed_at).to be_nil
  end

  it 'only returns open overdue tasks' do
    task.update!(due_at: 1.hour.ago)
    future = conversation.internal_tasks.create!(title: 'Later', created_by: administrator, due_at: 1.day.from_now)
    closed = conversation.internal_tasks.create!(title: 'Done', created_by: administrator, due_at: 1.day.ago, status: 'completed')

    get "/api/v1/accounts/#{account.id}/internal_tasks", params: { overdue: true }, headers: administrator.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.pluck('id')).to include(task.id)
    expect(response.parsed_body.pluck('id')).not_to include(future.id, closed.id)
  end

  it 'rejects actions when the feature is disabled' do
    account.disable_features!('internal_tasks')

    post "#{url}/claim", headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(task.reload.assigned_to).to be_nil
  end
end
