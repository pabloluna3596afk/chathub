require 'rails_helper'

RSpec.describe 'Internal task workspace', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/internal_tasks" }
  let(:headers) { administrator.create_new_auth_token }
  let(:task) { conversation.internal_tasks.create!(title: 'Send invoice', created_by: administrator, assigned_to: agent) }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  it 'uses the newest conversation the agent can access for the selected customer' do
    private_inbox = create(:inbox, account: account)
    create(:conversation, account: account, inbox: private_inbox, contact: conversation.contact, created_at: 1.minute.from_now)

    post base_url, params: { contact_id: conversation.contact_id, internal_task: { title: 'Call customer' } },
                   headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('conversation_id')).to eq(conversation.id)
    expect(response.parsed_body.fetch('title')).to eq('Call customer')
  end

  it 'rejects a customer without an accessible conversation without creating anything' do
    contact = create(:contact, account: account)
    create(:conversation, account: account, contact: contact)

    expect do
      post base_url, params: { contact_id: contact.id, internal_task: { title: 'Call customer' } },
                     headers: agent.create_new_auth_token, as: :json
    end.not_to change(InternalTask, :count)

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'deduplicates manual creation when the client retries its request' do
    attributes = { title: 'Call customer', request_id: SecureRandom.uuid, due_at: 1.day.from_now.iso8601 }

    expect do
      2.times do
        post base_url, params: { contact_id: conversation.contact_id, internal_task: attributes }, headers: headers, as: :json
        expect(response).to have_http_status(:success)
      end
    end.to change(InternalTask, :count).by(1)
  end

  it 'only offers people who can access the inbox' do
    outsider = create(:user, account: account, role: :agent)

    get "#{base_url}/context", params: { conversation_id: conversation.display_id }, headers: headers

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('agents').pluck('id')).to include(agent.id, administrator.id)
    expect(response.parsed_body.fetch('agents').pluck('id')).not_to include(outsider.id)
  end

  it 'rejects assigning a task to an agent outside its inbox' do
    outsider = create(:user, account: account, role: :agent)

    patch "#{base_url}/#{task.id}", params: { internal_task: { assigned_to_id: outsider.id } }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(task.reload.assigned_to).to eq(agent)
  end

  it 'does not expose tasks, search results or counts after inbox access is removed' do
    task
    conversation.inbox.inbox_members.find_by!(user: agent).destroy!
    agent_headers = agent.create_new_auth_token

    get base_url, headers: agent_headers
    expect(response.parsed_body).to eq([])
    get base_url, params: { q: 'invoice' }, headers: agent_headers
    expect(response.parsed_body).to eq([])
    get "#{base_url}/summary", headers: agent_headers
    expect(response.parsed_body.fetch('counts')).to eq('mine' => 0, 'all' => 0, 'unclaimed' => 0)
    get "#{base_url}/#{task.id}", headers: agent_headers
    expect(response).to have_http_status(:not_found)
  end

  it 'lets an administrator edit other fields after the assignee loses inbox access' do
    task
    conversation.inbox.inbox_members.find_by!(user: agent).destroy!

    patch "#{base_url}/#{task.id}", params: { internal_task: { title: 'Updated invoice' } }, headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload).to have_attributes(title: 'Updated invoice', assigned_to_id: agent.id)
  end

  it 'reports a bulk assignment error when the selected person cannot access the conversation' do
    outsider = create(:user, account: account, role: :agent)

    post "#{base_url}/bulk", params: { ids: [task.id], operation: 'assign', internal_task: { assigned_to_id: outsider.id } },
                             headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('results').first).to include('success' => false)
    expect(response.parsed_body.fetch('results').first.fetch('error')).to include(I18n.t('internal_tasks.errors.assignee_access'))
    expect(task.reload.assigned_to).to eq(agent)
  end

  it 'offers people with access through the conversation team' do
    teammate = create(:user, account: account, role: :agent)
    team = create(:team, account: account)
    create(:team_member, team: team, user: teammate)
    conversation.update!(team: team)

    get "#{base_url}/context", params: { conversation_id: conversation.display_id }, headers: headers

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('agents').pluck('id')).to include(teammate.id)
  end

  it 'keeps a creator able to see delegated work within an accessible conversation' do
    delegated = conversation.internal_tasks.create!(title: 'Review payment', created_by: agent, assigned_to: administrator)

    get "#{base_url}/#{delegated.id}", headers: agent.create_new_auth_token

    expect(response).to have_http_status(:success)
  end

  it 'honors Enterprise conversation permissions in lists, counts and assignment choices' do
    task
    role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    agent_headers = agent.create_new_auth_token

    get base_url, params: { page: 1 }, headers: agent_headers
    expect(response.parsed_body).to eq([])
    get "#{base_url}/summary", headers: agent_headers
    expect(response.parsed_body.fetch('counts').fetch('mine')).to eq(0)
    get "#{base_url}/context", params: { conversation_id: conversation.display_id }, headers: headers
    expect(response.parsed_body.fetch('agents').pluck('id')).not_to include(agent.id)

    create(:conversation_participant, conversation: conversation, account: account, user: agent)
    get base_url, params: { page: 1 }, headers: agent_headers
    expect(response.parsed_body.pluck('id')).to include(task.id)
  end

  it 'keeps list queries constant as distinct tasks, contacts and assignees grow' do
    task
    queries = []
    subscription = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] if payload[:sql].start_with?('SELECT') && !payload[:cached]
    end
    get base_url, params: { page: 1 }, headers: headers
    initial_count = queries.length
    expect(response).to have_http_status(:success)
    ActiveSupport::Notifications.unsubscribe(subscription)

    6.times do
      owner = create(:user, account: account, role: :agent)
      create(:inbox_member, inbox: conversation.inbox, user: owner)
      chat = create(:conversation, account: account, inbox: conversation.inbox)
      chat.internal_tasks.create!(title: 'Review invoice', created_by: administrator, assigned_to: owner)
    end

    queries.clear
    subscription = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] if payload[:sql].start_with?('SELECT') && !payload[:cached]
    end
    get base_url, params: { page: 1 }, headers: headers
    expect(response).to have_http_status(:success)
    expect(response.parsed_body.length).to eq(7)
    expect(queries.length).to be <= initial_count + 2
  ensure
    ActiveSupport::Notifications.unsubscribe(subscription)
  end

  it 'requires a reason for blocking and retains it when undoing completion' do
    patch "#{base_url}/#{task.id}", params: { internal_task: { status: 'blocked' } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base_url}/#{task.id}", params: { internal_task: { status: 'blocked', blocked_reason: 'Missing tax ID' } }, headers: headers, as: :json
    expect(response).to have_http_status(:success)

    post "#{base_url}/#{task.id}/complete", headers: headers, as: :json
    expect(response).to have_http_status(:success)
    event_id = response.parsed_body.fetch('events').reverse.find { |event| event['event_type'] == 'completed' }.fetch('id')
    post "#{base_url}/#{task.id}/undo", params: { completion_event_id: event_id }, headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload).to have_attributes(status: 'blocked', blocked_reason: 'Missing tax ID', completed_at: nil)
  end

  it 'rejects a stale undo after another status transition' do
    post "#{base_url}/#{task.id}/complete", headers: headers, as: :json
    event_id = response.parsed_body.fetch('events').reverse.find { |event| event['event_type'] == 'completed' }.fetch('id')
    patch "#{base_url}/#{task.id}", params: { internal_task: { status: 'pending' } }, headers: headers, as: :json
    post "#{base_url}/#{task.id}/complete", headers: headers, as: :json

    post "#{base_url}/#{task.id}/undo", params: { completion_event_id: event_id }, headers: headers, as: :json

    expect(response).to have_http_status(:conflict)
    expect(task.reload.status).to eq('completed')
  end

  it 'returns partial bulk outcomes without revealing an inaccessible task' do
    private_task = create(:conversation, account: account).internal_tasks.create!(title: 'Hidden billing', created_by: administrator)

    post "#{base_url}/bulk", params: { ids: [task.id, private_task.id], operation: 'complete' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('results').pluck('success')).to eq([true, false])
    expect(response.body).not_to include('Hidden billing')
    expect(task.reload.status).to eq('completed')
    expect(private_task.reload.status).to eq('pending')
  end

  it 'keeps dates, metadata, templates and notes when editing other fields' do
    template = TaskTemplate.create!(account: account, key: 'invoice', title: 'Invoice')
    task.update!(task_template: template, due_at: 2.days.from_now, metadata: { invoice_number: 'A123' })
    task.events.create!(event_type: 'comment', user: administrator, metadata: { comment: 'Keep this note' })
    due_at = task.due_at
    event_ids = task.events.pluck(:id)

    patch "#{base_url}/#{task.id}", params: { internal_task: { title: 'Confirm invoice', priority: 'urgent' } }, headers: headers, as: :json

    expect(response).to have_http_status(:success)
    expect(task.reload).to have_attributes(task_template_id: template.id, due_at: due_at, metadata: { 'invoice_number' => 'A123' })
    expect(task.events.pluck(:id)).to include(*event_ids)
  end

  it 'groups today by the account timezone rather than UTC' do
    account.update!(reporting_timezone: 'America/Guayaquil')
    travel_to(Time.utc(2026, 12, 28, 2, 30)) do
      conversation.internal_tasks.create!(title: 'Today', created_by: administrator, due_at: Time.utc(2026, 12, 28, 4, 45))
      conversation.internal_tasks.create!(title: 'Tomorrow', created_by: administrator, due_at: Time.utc(2026, 12, 28, 5, 15))

      get "#{base_url}/summary", headers: headers

      expect(response).to have_http_status(:success)
      expect(response.parsed_body.fetch('groups')).to include('today' => 1, 'upcoming' => 1)
      expect(response.parsed_body.fetch('timezone')).to eq('America/Guayaquil')
    end
  end

  ['not-a-date', 123, '2026-12-27', '2026-99-99T16:00:00Z'].each do |date|
    it "rejects an invalid due date #{date.inspect}" do
      patch "#{base_url}/#{task.id}", params: { internal_task: { due_at: date } }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(task.reload.due_at).to be_nil
    end
  end
end
