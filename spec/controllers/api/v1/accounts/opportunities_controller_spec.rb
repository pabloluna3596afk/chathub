require 'rails_helper'

RSpec.describe 'Opportunities API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:path) { "/api/v1/accounts/#{account.id}/opportunities" }

  before do
    account.enable_features!('sales_pipeline')
    Pipelines::ActivateService.new(account: account).perform
  end

  %w[move win lose reopen].each do |action|
    it "returns the new history in the #{action} response without a Cable event" do
      stage = account.pipeline_stages.find_by!(system_key: action == 'reopen' ? 'won' : 'new')
      opportunity = create(:opportunity, account: account, pipeline_stage: stage,
                                         closed_at: action == 'reopen' ? Time.current : nil)
      payload = case action
                when 'move' then { pipeline_stage_id: account.pipeline_stages.find_by!(name: 'Interested').id, reason: 'manual' }
                when 'lose' then { lost_reason_id: account.opportunity_lost_reasons.first.id }
                else {}
                end
      post "#{path}/#{opportunity.id}/#{action}", params: payload, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      latest = opportunity.stage_changes.order(id: :desc).first
      expect(response.parsed_body.fetch('stage_changes').first).to include('id' => latest.id, 'to_stage_name' => latest.to_stage_name)
    end
  end

  it 'returns 403 before accessing any opportunity when the feature is disabled' do
    account.disable_features!('sales_pipeline')
    get path, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to eq('error' => 'Feature not enabled')
  end

  it 'shows the latest public message and inbox without exposing private notes' do
    inbox = create(:inbox, account: account, channel: create(:channel_api, account: account))
    create(:inbox_member, user: agent, inbox: inbox)
    contact = create(:contact, account: account)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    opportunity = create(:opportunity, account: account, contact: contact, conversation: conversation,
                                       pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'))
    create(:message, account: account, inbox: inbox, conversation: conversation, content: 'Public request', private: false)
    create(:message, account: account, inbox: inbox, conversation: conversation, content: 'Private note', private: true)

    get "#{path}/#{opportunity.id}", headers: agent.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('last_message', 'content')).to eq('Public request')
    expect(response.parsed_body['inbox']).to eq('name' => inbox.name, 'channel_type' => inbox.channel_type)
    expect(response.body).not_to include('Private note')
  end

  it 'creates an opportunity for an explicit open stage and rejects a second open one' do
    contact = create(:contact, account: account)
    stage = account.pipeline_stages.find_by!(name: 'Interested')
    payload = { contact_id: contact.id, pipeline_stage_id: stage.id, amount: 120.5 }

    post path, params: payload, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig('stage', 'id')).to eq(stage.id)
    expect(response.parsed_body['amount']).to eq('120.5')
    existing_id = response.parsed_body['id']

    post path, params: { contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body).to eq('error' => 'open_opportunity_exists', 'opportunity_id' => existing_id)
  end

  it 'resolves assignees in the current account and allows explicit unassignment' do
    contact = create(:contact, account: account)
    stage = account.pipeline_stages.find_by!(system_key: 'new')
    opportunity = create(:opportunity, account: account, contact: contact, pipeline_stage: stage, assignee: admin)
    foreign_user = create(:user)

    post path, params: { contact_id: contact.id, assignee_id: foreign_user.id }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)

    patch "#{path}/#{opportunity.id}", params: { assignee_id: nil }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(opportunity.reload.assignee).to be_nil
  end

  it 'validates path IDs before opportunity lookups' do
    contact = create(:contact, account: account)
    opportunity = create(:opportunity, account: account, contact: contact,
                                       pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'))
    foreign_account = create(:account)
    foreign_contact = create(:contact, account: foreign_account)
    foreign_opportunity = create(:opportunity, account: foreign_account, contact: foreign_contact,
                                               pipeline_stage: create(:pipeline_stage, account: foreign_account))

    ["#{opportunity.id}suffix", '0', '-1', '1.5'].each do |invalid_id|
      get "#{path}/#{invalid_id}", headers: agent.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
    end

    get "#{path}/#{opportunity.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)

    get "#{path}/#{foreign_opportunity.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'returns 422 without partial edits when a closed opportunity is won again' do
    contact = create(:contact, account: account)
    stage = account.pipeline_stages.find_by!(system_key: 'won')
    opportunity = create(:opportunity, account: account, contact: contact, pipeline_stage: stage, amount: 10)

    post "#{path}/#{opportunity.id}/win", params: { amount: 99 }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(opportunity.reload.amount).to eq(10)
  end

  it 'uses the prior open stage to reopen a loss and clears its loss fields' do
    contact = create(:contact, account: account)
    open_stage = account.pipeline_stages.find_by!(system_key: 'new')
    lost_stage = account.pipeline_stages.find_by!(system_key: 'lost')
    reason = account.opportunity_lost_reasons.first
    opportunity = create(:opportunity, account: account, contact: contact, pipeline_stage: lost_stage,
                                       status: 'lost', lost_reason: reason, lost_note: 'Price', closed_at: Time.current)
    OpportunityStageChange.create!(account: account, opportunity: opportunity, from_stage: open_stage,
                                   from_stage_name: open_stage.name, to_stage: lost_stage, to_stage_name: lost_stage.name,
                                   actor_type: 'user', user: agent, reason: 'lost', created_at: Time.current)

    post "#{path}/#{opportunity.id}/reopen", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(opportunity.reload).to have_attributes(status: 'open', pipeline_stage: open_stage, closed_at: nil,
                                                  lost_reason: nil, lost_note: nil)
  end

  it 'rejects loss without a reason, malformed amount types and cross-account IDs' do
    contact = create(:contact, account: account)
    opportunity = create(:opportunity, account: account, contact: contact,
                                       pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'))
    post "#{path}/#{opportunity.id}/lose", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    patch "#{path}/#{opportunity.id}", params: { amount: '25.50' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    foreign_account = create(:account)
    foreign_contact = create(:contact, account: foreign_account)
    foreign_stage = create(:pipeline_stage, account: foreign_account)
    foreign_opportunity = create(:opportunity, account: foreign_account, contact: foreign_contact, pipeline_stage: foreign_stage)
    get "#{path}/#{foreign_opportunity.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'allows agents to see opportunities assigned to other account members and rejects malformed filters' do
    contact = create(:contact, account: account)
    opportunity = create(:opportunity, account: account, contact: contact,
                                       pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'), assignee: admin)

    get path, headers: agent.create_new_auth_token
    expect(response.parsed_body.dig('payload', 0, 'id')).to eq(opportunity.id)

    get path, params: { page: 'not-a-page' }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'accepts valid filtered GETs with and without JSON content type' do
    contact = create(:contact, account: account)
    create(:opportunity, account: account, contact: contact,
                         pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'))
    filters = { contact_id: contact.id.to_s, status: 'open' }

    get path, params: filters, headers: agent.create_new_auth_token.merge('Content-Type' => 'application/json')
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('payload', 0, 'contact', 'id')).to eq(contact.id)

    get path, params: filters, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('payload', 0, 'contact', 'id')).to eq(contact.id)
  end

  it 'rejects malformed GET filters and a real JSON GET body' do
    contact = create(:contact, account: account)
    headers = agent.create_new_auth_token.merge('Content-Type' => 'application/json')
    [
      { contact_id: [contact.id.to_s] },
      { stage_id: { id: '1' } },
      { contact_id: '1.5' },
      { unknown_filter: 'x' }
    ].each do |filters|
      get path, params: filters, headers: headers
      expect(response).to have_http_status(:unprocessable_entity)
    end

    auth_headers = agent.create_new_auth_token
    env = Rack::MockRequest.env_for("#{path}?status=open", method: 'GET', input: '{"status":"open"}')
    env['CONTENT_TYPE'] = 'application/json'
    env['HTTP_ACCEPT'] = 'application/json'
    auth_headers.each { |key, value| env["HTTP_#{key.upcase.tr('-', '_')}"] = value }
    status, = Rails.application.call(env)
    expect(status).to eq(422)
  end

  %w[index board].each do |view|
    it "filters #{view} with several owners including unassigned, stages, statuses, inboxes and sources" do
      stage = account.pipeline_stages.find_by!(system_key: 'new')
      first_inbox = create(:inbox, account: account)
      second_inbox = create(:inbox, account: account)
      create(:inbox_member, user: agent, inbox: first_inbox)
      create(:inbox_member, user: agent, inbox: second_inbox)
      first = create(:opportunity, account: account, pipeline_stage: stage, inbox: first_inbox, assignee: admin, source: 'manual')
      second = create(:opportunity, account: account, pipeline_stage: stage, inbox: second_inbox, assignee: nil, source: 'ad')
      create(:opportunity, account: account, pipeline_stage: stage, assignee: agent, source: 'organic')
      endpoint = view == 'board' ? "#{path}/board" : path
      get endpoint, params: { assignee_id: [admin.id.to_s, '0'], source: %w[manual ad], status: %w[open won],
                              stage_id: account.pipeline_stages.pluck(:id).map(&:to_s),
                              inbox_id: [first_inbox.id.to_s, second_inbox.id.to_s] }, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:ok)
      rows = if view == 'board'
               response.parsed_body.fetch('stages').flat_map { |item| item.fetch('opportunities') }
             else
               response.parsed_body.fetch('payload')
             end
      expect(rows.pluck('id')).to contain_exactly(first.id, second.id)

      get endpoint, params: { source: %w[manual invalid] }, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
      get endpoint, params: { assignee_id: ['0', '1.5'] }, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'resolves creation conversation by account-scoped public display ID only' do
    contact = create(:contact, account: account)
    misleading_conversation = create(:conversation, account: account, contact: contact)
    other_account = create(:account)
    foreign_contact = create(:contact, account: other_account)
    foreign_conversation = create(:conversation, account: other_account, contact: foreign_contact)
    conversation = create(:conversation, account: account, contact: contact)
    public_display_id = misleading_conversation.id
    misleading_conversation.update!(display_id: misleading_conversation.display_id + 10_000)
    foreign_conversation.update!(display_id: public_display_id)
    conversation.update!(display_id: public_display_id)
    expect(conversation.display_id).to eq(misleading_conversation.id)
    expect(foreign_conversation.display_id).to eq(conversation.display_id)

    post path, params: { contact_id: contact.id, conversation_display_id: public_display_id },
               headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:created)
    expect(response.parsed_body).to include('conversation_id' => conversation.id,
                                            'conversation_display_id' => public_display_id)
    expect(response.parsed_body['conversation_id']).not_to eq(misleading_conversation.id)

    other_contact = create(:contact, account: account)
    post path, params: { contact_id: other_contact.id, conversation_display_id: public_display_id },
               headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post path, params: { contact_id: foreign_contact.id, conversation_display_id: public_display_id },
               headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'allows omitted or null public conversation ID and rejects invalid or legacy IDs' do
    [nil, :omitted].each do |value|
      contact = create(:contact, account: account)
      payload = { contact_id: contact.id }
      payload[:conversation_display_id] = value unless value == :omitted
      post path, params: payload, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:created)
      expect(response.parsed_body['conversation_id']).to be_nil
      expect(response.parsed_body['conversation_display_id']).to be_nil
    end

    contact = create(:contact, account: account)
    ['1', 0, 1.5].each do |invalid_id|
      post path, params: { contact_id: contact.id, conversation_display_id: invalid_id },
                 headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(Opportunity.where(contact: contact)).to be_empty
    end

    post path, params: { contact_id: contact.id, conversation_id: 1 }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(Opportunity.where(contact: contact)).to be_empty
  end

  it 'rejects an explicitly wrapped client request body' do
    contact = create(:contact, account: account)
    post path, params: { opportunity: { contact_id: contact.id } }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(Opportunity.where(contact: contact)).to be_empty
  end

  it 'does not let an agent delete an opportunity' do
    contact = create(:contact, account: account)
    opportunity = create(:opportunity, account: account, contact: contact,
                                       pipeline_stage: account.pipeline_stages.find_by!(system_key: 'new'))

    delete "#{path}/#{opportunity.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
    expect(opportunity).to be_persisted
  end

  it 'searches the board by contact using the same query as the list' do
    matching = create(:contact, account: account, name: 'Board Search Match')
    other = create(:contact, account: account, name: 'Another customer')
    stage = account.pipeline_stages.find_by!(system_key: 'new')
    sale = create(:opportunity, account: account, contact: matching, pipeline_stage: stage)
    create(:opportunity, account: account, contact: other, pipeline_stage: stage)

    get "#{path}/board", params: { q: 'Board Search Match' }, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:ok)
    ids = response.parsed_body.fetch('stages').flat_map { |column| column.fetch('opportunities').pluck('id') }
    expect(ids).to eq([sale.id])
  end

  describe 'board message previews' do
    let(:stage) { account.pipeline_stages.find_by!(system_key: 'new') }
    let(:contact) { create(:contact, account: account) }
    let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
    let(:conversation) { create(:conversation, account: account, contact: contact, inbox: inbox) }
    let(:opportunity) { create(:opportunity, account: account, contact: contact, pipeline_stage: stage, conversation: conversation) }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    it 'returns null without an origin conversation' do
      record = create(:opportunity, account: account, pipeline_stage: stage)

      get "#{path}/board", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      row = response.parsed_body['stages'].flat_map { |column| column['opportunities'] }.find { |item| item['id'] == record.id }
      expect(row).to include('last_message' => nil)
    end

    it 'does not use messages from another conversation or account when the origin has no messages' do
      opportunity
      other_conversation = create(:conversation, account: account)
      create(:message, account: account, conversation: other_conversation, content: 'Other contact')
      create(:message, content: 'Other account')

      get "#{path}/board", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      row = response.parsed_body['stages'].flat_map { |column| column['opportunities'] }.sole
      expect(row).to include('id' => opportunity.id, 'last_message' => nil)
    end

    it 'returns the latest public incoming message and excludes newer private notes and activity' do
      opportunity
      create(:message, account: account, conversation: conversation, message_type: :outgoing, created_at: 4.minutes.ago)
      incoming = create(:message, account: account, conversation: conversation, content: 'Public reply', created_at: 3.minutes.ago)
      create(:message, account: account, conversation: conversation, message_type: :outgoing, private: true,
                       content: 'Private note', created_at: 2.minutes.ago)
      create(:message, account: account, conversation: conversation, message_type: :activity, created_at: 1.minute.ago)

      get "#{path}/board", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      row = response.parsed_body['stages'].flat_map { |column| column['opportunities'] }.sole
      expect(row['last_message']).to eq('content' => 'Public reply', 'created_at' => incoming.created_at.to_i, 'incoming' => true,
                                        'author' => 'contact', 'author_name' => incoming.sender.name, 'attachments' => [])
      expect(response.body).not_to include('Private note')
    end

    it 'returns the latest public outgoing message, breaking timestamp ties by message ID' do
      opportunity
      timestamp = 1.minute.ago
      create(:message, account: account, conversation: conversation, created_at: timestamp)
      outgoing = create(:message, account: account, conversation: conversation, message_type: :outgoing,
                                  content: 'Public response', created_at: timestamp)
      outgoing.attachments.create!(account: account, file_type: 'audio')

      get "#{path}/board", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      row = response.parsed_body['stages'].flat_map { |column| column['opportunities'] }.sole
      expect(row['last_message']).to eq('content' => 'Public response', 'created_at' => outgoing.created_at.to_i, 'incoming' => false,
                                        'author' => 'agent', 'author_name' => outgoing.sender.name,
                                        'attachments' => [{ 'file_type' => 'audio' }])
    end

    it 'includes preview in details while keeping index and shared Cable payload unchanged' do
      opportunity
      create(:message, account: account, conversation: conversation)

      get path, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].sole).not_to have_key('last_message')

      get "#{path}/#{opportunity.id}", headers: agent.create_new_auth_token
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to have_key('last_message')
      expect(OpportunitySerializer.new(opportunity).as_json).not_to have_key(:last_message)
    end
  end

  it 'loads a board for three stages and fifteen opportunities without per-contact or per-message queries' do
    stages = account.pipeline_stages.where(kind: 'open').first(3)
    inbox = create(:inbox, account: account, channel: create(:channel_api, account: account))
    create(:inbox_member, user: agent, inbox: inbox)
    stages.each do |stage|
      5.times do
        contact = create(:contact, account: account)
        conversation = create(:conversation, account: account, contact: contact, inbox: inbox)
        create(:message, account: account, conversation: conversation, content: "Contact #{contact.id}")
        create(:opportunity, account: account, contact: contact, pipeline_stage: stage, conversation: conversation)
      end
    end
    sql = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _start, _finish, _id, payload|
      sql << payload[:sql] unless payload[:name]&.match?(/SCHEMA|TRANSACTION/)
    end

    get "#{path}/board", headers: agent.create_new_auth_token
    ActiveSupport::Notifications.unsubscribe(subscriber)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['stages'].sum { |stage| stage['count'] }).to eq(15)
    expect(sql.grep(/FROM "contacts"[^\n]*WHERE "contacts"\."id" =/i)).to be_empty
    expect(sql.grep(/SELECT DISTINCT ON \(conversation_id\)/i).size).to eq(1)
    expect(sql.grep(/FROM "messages"/i).size).to eq(1)
    rows = response.parsed_body['stages'].flat_map { |stage| stage['opportunities'] }
    expect(rows).to all(include('last_message' => include('incoming' => true)))
    expect(rows.map { |row| row.dig('last_message', 'content') }).to match_array(rows.map { |row| "Contact #{row.dig('contact', 'id')}" })
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end
end
