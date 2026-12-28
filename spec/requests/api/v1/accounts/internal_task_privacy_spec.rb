require 'rails_helper'

RSpec.describe 'Internal task source message visibility', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account, assignee: administrator) }
  let(:message) do
    create(:message, account: account, conversation: conversation, sender: administrator, private: true, content: 'Private billing detail')
  end
  let(:task) { conversation.internal_tasks.create!(title: 'Review payment', created_by: administrator, source_message: message) }
  let(:url) { "/api/v1/accounts/#{account.id}/internal_tasks/#{task.id}" }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  it 'hides an anchored private note from a task pool agent who cannot see the note' do
    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).not_to have_key('source_message')
    expect(response.body).not_to include('Private billing detail')
  end

  it 'continues showing the anchored note to an administrator' do
    get url, headers: administrator.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('source_message').fetch('content')).to eq('Private billing detail')
  end

  it 'does not grant note access merely by assigning the task' do
    task.update!(assigned_to: agent)

    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).not_to have_key('source_message')
  end

  it 'keeps public anchors available for delegated work' do
    message.update!(private: false)

    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('source_message').fetch('id')).to eq(message.id)
  end
end
