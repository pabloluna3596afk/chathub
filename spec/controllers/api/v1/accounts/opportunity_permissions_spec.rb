require 'rails_helper'

# A sale is another view of its conversation: the rules of the inbox and its agents apply on every path.
RSpec.describe 'Opportunity permissions', type: :request do
  let(:account) { create(:account) }
  let(:path) { "/api/v1/accounts/#{account.id}/opportunities" }
  let(:stage) { account.pipeline_stages.find_by!(system_key: 'new') }
  let(:next_stage) { account.pipeline_stages.find_by!(system_key: 'in_conversation') }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false, channel: create(:channel_api, account: account)) }
  let(:hidden_contact) { create(:contact, account: account, name: 'Hidden Person', phone_number: '+593999111222') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: hidden_contact, assignee: member) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:member) { create(:user, account: account, role: :agent).tap { |user| create(:inbox_member, user: user, inbox: inbox) } }
  let(:outsider) { create(:user, account: account, role: :agent) }
  let!(:linked) do
    create(:opportunity, account: account, contact: hidden_contact, pipeline_stage: stage, conversation: conversation,
                         inbox_id: inbox.id, amount: 700)
  end
  let!(:manual) do
    create(:opportunity, account: account, pipeline_stage: stage, amount: 30,
                         contact: create(:contact, account: account, name: 'Walk in', phone_number: '+593988000000'))
  end

  before do
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: hidden_contact, content: 'Secret words')
    clear_enqueued_jobs
  end

  # Runs before the records above, which need the stages.
  prepend_before do
    account.enable_features!('sales_pipeline')
    Pipelines::ActivateService.new(account: account).perform
  end

  def custom_role_user(*permissions, in_inbox: true)
    user = create(:user, account: account, role: :agent)
    role = create(:custom_role, account: account, permissions: permissions + ['contact_view_all'])
    user.account_users.find_by!(account: account).update!(custom_role: role)
    create(:inbox_member, user: user, inbox: inbox) if in_inbox
    user
  end

  def fetch(user, target, **params)
    get target, params: params, headers: user.create_new_auth_token
    response
  end

  def ids(user, **params)
    expect(fetch(user, path, **params)).to have_http_status(:ok)
    response.parsed_body['payload'].pluck('id')
  end

  def expect_nothing_hidden
    ['Hidden Person', '+593999111222', 'Secret words', inbox.name].each { |text| expect(response.body).not_to include(text) }
  end

  def realtime_messages(&)
    messages = Hash.new { |hash, token| hash[token] = [] }
    allow(ActionCable.server).to receive(:broadcast) { |token, message| messages[token] << message }
    perform_enqueued_jobs(only: [Opportunities::BroadcastJob, Opportunities::ConversationChangedJob, ActionCableBroadcastJob], &)
    messages
  end

  shared_examples 'a person who sees the linked sale' do
    it 'is in the audience of its events' do
      user
      tokens = Opportunities::AudienceService.for_opportunity(Opportunity.find(linked.id)).tokens
      expect(tokens).to include(user.pubsub_token)
    end

    it 'reads it in the list, search and detail' do
      expect(ids(user)).to contain_exactly(linked.id, manual.id)
      expect(ids(user, q: '999111222')).to eq([linked.id])
      expect(fetch(user, "#{path}/#{linked.id}").parsed_body.dig('last_message', 'content')).to eq('Secret words')
    end

    it 'sees it in the board with its counts and totals' do
      column = fetch(user, "#{path}/board").parsed_body['stages'].find { |item| item['id'] == stage.id }
      expect(column).to include('opportunities_count' => 2, 'count' => 2, 'amount_total' => '730.0')
      expect(column['opportunities'].pluck('id')).to contain_exactly(linked.id, manual.id)
    end

    it 'moves and edits it' do
      post "#{path}/#{linked.id}/move", params: { pipeline_stage_id: next_stage.id }, headers: user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      patch "#{path}/#{linked.id}", params: { amount: 5 }, headers: user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(linked.reload).to have_attributes(pipeline_stage: next_stage, amount: 5)
    end
  end

  shared_examples 'a person who does not see the linked sale' do
    it 'gets nothing of it in the list, search, filters, or detail' do
      expect(ids(user)).to eq([manual.id])
      expect(response.parsed_body.dig('meta', 'count')).to eq(1)
      expect_nothing_hidden
      expect(ids(user, q: '999111222')).to be_empty
      expect(ids(user, q: 'Hidden')).to be_empty
      expect(ids(user, contact_id: hidden_contact.id)).to be_empty
      expect(ids(user, inbox_id: inbox.id)).to be_empty

      expect(fetch(user, "#{path}/#{linked.id}")).to have_http_status(:not_found)
      expect_nothing_hidden
    end

    it 'gets a board whose counts and totals leave it out' do
      column = fetch(user, "#{path}/board").parsed_body['stages'].find { |item| item['id'] == stage.id }
      expect(column).to include('opportunities_count' => 1, 'count' => 1, 'amount_total' => '30.0')
      expect(column['opportunities'].pluck('id')).to eq([manual.id])
      expect_nothing_hidden
    end

    it 'counts only its own sales in the settings and the stage catalog' do
      settings = fetch(user, "/api/v1/accounts/#{account.id}/sales_pipeline").parsed_body
      expect(settings['stages'].find { |item| item['id'] == stage.id }['opportunities_count']).to eq(1)
      catalog = fetch(user, "/api/v1/accounts/#{account.id}/pipeline_stages").parsed_body
      expect(catalog.find { |item| item['id'] == stage.id }['opportunities_count']).to eq(1)
    end

    it 'cannot move, edit, close or reopen it' do
      { move: { pipeline_stage_id: next_stage.id }, win: {}, reopen: {},
        lose: { lost_reason_id: account.opportunity_lost_reasons.first.id } }.each do |action, params|
        post "#{path}/#{linked.id}/#{action}", params: params, headers: user.create_new_auth_token, as: :json
        expect(response).to have_http_status(:not_found), action.to_s
      end
      patch "#{path}/#{linked.id}", params: { amount: 1 }, headers: user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
      expect(linked.reload).to have_attributes(status: 'open', amount: 700, pipeline_stage: stage)
    end

    it 'learns that another sale is open without any of its data' do
      post path, params: { contact_id: hidden_contact.id }, headers: user.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to eq('error' => 'open_opportunity_restricted')
    end

    it 'cannot link a sale to that conversation' do
      other = create(:conversation, account: account, inbox: inbox, assignee: member)
      post path, params: { contact_id: other.contact_id, conversation_display_id: other.display_id },
                 headers: user.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
      expect(Opportunity.where(contact_id: other.contact_id)).to be_empty
    end

    it 'does not receive its realtime data nor any identifier' do
      user
      messages = realtime_messages do
        %w[opportunity_created opportunity_updated opportunity_deleted].each do |name|
          ActionCableListener.instance.public_send(name, Events::Base.new(name.tr('_', '.'), Time.current, opportunity: linked, account: account))
        end
      end

      generic = { event: 'opportunity.invalidated', data: { account_id: account.id, access_changed: true } }
      expect(messages[member.pubsub_token].pluck(:event)).to eq(%w[opportunity.created opportunity.updated opportunity.invalidated])
      expect(messages[user.pubsub_token]).to eq([generic])
      expect(messages[member.pubsub_token].last).to eq(generic)
    end
  end

  describe 'administrator without inbox membership' do
    let(:user) { admin }

    it_behaves_like 'a person who sees the linked sale'
  end

  describe 'agent of the inbox' do
    let(:user) { member }

    it_behaves_like 'a person who sees the linked sale'
  end

  describe 'agent without the inbox' do
    let(:user) { outsider }

    it_behaves_like 'a person who does not see the linked sale'

    it 'loses the sale when removed from the inbox' do
      expect(ids(member)).to include(linked.id)
      inbox.remove_members([member.id])
      expect(ids(member)).to eq([manual.id])
    end
  end

  describe 'custom role without conversation permissions' do
    let(:user) { custom_role_user('contact_manage') }

    it_behaves_like 'a person who does not see the linked sale'
  end

  describe 'custom role limited to its own conversations' do
    let(:user) { custom_role_user('conversation_participating_manage') }

    it_behaves_like 'a person who does not see the linked sale'

    context 'when it participates in the conversation' do
      before { conversation.conversation_participants.create!(user: user) }

      it_behaves_like 'a person who sees the linked sale'
    end
  end

  describe 'custom role limited to unassigned conversations' do
    let(:user) { custom_role_user('conversation_unassigned_manage') }

    it_behaves_like 'a person who does not see the linked sale'

    context 'when nobody owns the conversation' do
      before { conversation.update!(assignee: nil) }

      it_behaves_like 'a person who sees the linked sale'
    end
  end

  describe 'custom role with every conversation' do
    let(:user) { custom_role_user('conversation_manage') }

    it_behaves_like 'a person who sees the linked sale'

    it 'still needs the inbox' do
      expect(ids(custom_role_user('conversation_manage', in_inbox: false))).to eq([manual.id])
    end
  end

  describe 'team of the conversation, without the inbox' do
    let(:team) { create(:team, account: account) }

    before { conversation.update!(team: team) }

    context 'with an agent' do
      let(:user) { create(:user, account: account, role: :agent).tap { |agent| create(:team_member, team: team, user: agent) } }

      it_behaves_like 'a person who sees the linked sale'

      it 'creates a sale from a conversation of the team' do
        other = create(:conversation, account: account, inbox: inbox, team: team)
        post path, params: { contact_id: other.contact_id, conversation_display_id: other.display_id },
                   headers: user.create_new_auth_token, as: :json
        expect(response).to have_http_status(:created)
      end
    end

    context 'with a custom role limited to its own conversations' do
      let(:user) do
        custom_role_user('conversation_participating_manage', in_inbox: false).tap { |agent| create(:team_member, team: team, user: agent) }
      end

      it_behaves_like 'a person who does not see the linked sale'
    end
  end

  describe 'events that were already queued' do
    let(:event) { Events::Base.new('opportunity.updated', Time.current, opportunity: linked, account: account) }

    before do
      member
      ActionCableListener.instance.opportunity_updated(event)
    end

    it 'checks access when they are delivered, not when they were queued' do
      InboxMember.find_by!(user: member, inbox: inbox).destroy!

      expect(realtime_messages { perform_enqueued_jobs }[member.pubsub_token].pluck(:event)).not_to include('opportunity.updated')
    end

    it 'sends the sale as it is at delivery' do
      linked.update!(amount: 999)

      sale = realtime_messages { perform_enqueued_jobs }[member.pubsub_token].find { |message| message[:event] == 'opportunity.updated' }
      expect(sale.dig(:data, :opportunity, :amount)).to eq('999.0')
    end

    it 'sends nothing once Sales is turned off' do
      account.disable_features!('sales_pipeline')

      expect(realtime_messages { perform_enqueued_jobs }.values.flatten.pluck(:event)).not_to include('opportunity.updated')
    end
  end

  it 'keeps another account out of every path' do
    foreign_admin = create(:user, account: create(:account), role: :administrator)
    [path, "#{path}/board", "#{path}/#{linked.id}"].each do |target|
      expect(fetch(foreign_admin, target)).to have_http_status(:unauthorized)
      expect_nothing_hidden
    end
  end

  describe 'a customer with a chat in the inbox of the agent and a sale in another one' do
    let(:own_chat) do
      own_inbox = create(:inbox, account: account, channel: create(:channel_api, account: account))
      create(:inbox_member, user: outsider, inbox: own_inbox)
      create(:conversation, account: account, inbox: own_inbox, contact: hidden_contact)
    end

    it 'gives the chat panel nothing of that sale' do
      own_chat
      [{ status: 'open' }, {}].each do |filters|
        expect(ids(outsider, contact_id: hidden_contact.id, **filters)).to be_empty
        expect(response.parsed_body.dig('meta', 'count')).to eq(0)
        ['Hidden Person', '700', 'Secret words', inbox.name].each { |text| expect(response.body).not_to include(text) }
      end
      expect(ids(member, contact_id: hidden_contact.id)).to eq([linked.id])
    end

    it 'does not reveal it when creating a sale from the chat' do
      post path, params: { contact_id: hidden_contact.id, conversation_display_id: own_chat.display_id },
                 headers: outsider.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to eq('error' => 'open_opportunity_restricted')
      expect(hidden_contact.opportunities.count).to eq(1)
    end
  end

  it 'answers with the existing sale when the person can see it' do
    post path, params: { contact_id: hidden_contact.id }, headers: member.create_new_auth_token, as: :json

    expect(response.parsed_body).to eq('error' => 'open_opportunity_exists', 'opportunity_id' => linked.id)
  end

  it 'hides the open sale of another inbox when reopening an older one' do
    closed = create(:opportunity, account: account, contact: hidden_contact, status: 'won', closed_at: 1.day.ago,
                                  pipeline_stage: account.pipeline_stages.find_by!(system_key: 'won'))

    post "#{path}/#{closed.id}/reopen", headers: outsider.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body).to eq('error' => 'open_opportunity_restricted')
  end

  it 'keeps the inbox rule after the conversation is deleted' do
    linked.update!(conversation: nil)

    expect(ids(member)).to include(linked.id)
    expect(ids(admin)).to include(linked.id)
    expect(ids(outsider)).to eq([manual.id])
    expect(ids(custom_role_user('conversation_participating_manage'))).to eq([manual.id])
    expect(Opportunities::AudienceService.for_opportunity(linked.reload).agents).to eq([member])
  end

  it 'sends the events of a sale without origin to everyone who uses Sales' do
    outsider
    expect(Opportunities::AudienceService.for_opportunity(manual).agents).to include(member, outsider)
  end

  describe 'assignee' do
    it 'accepts only people with access to the inbox' do
      patch "#{path}/#{linked.id}", params: { assignee_id: outsider.id }, headers: member.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to eq('error' => 'assignee_without_inbox_access')
      expect(linked.reload.assignee).to be_nil

      [member, admin].each do |user|
        patch "#{path}/#{linked.id}", params: { assignee_id: user.id }, headers: member.create_new_auth_token, as: :json
        expect(response).to have_http_status(:ok)
        expect(linked.reload.assignee).to eq(user)
      end
    end

    it 'applies the same rule when creating from a conversation' do
      other = create(:conversation, account: account, inbox: inbox)
      post path, params: { contact_id: other.contact_id, conversation_display_id: other.display_id, assignee_id: outsider.id },
                 headers: member.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Opportunity.where(contact_id: other.contact_id)).to be_empty
    end

    it 'accepts any member for a sale without origin' do
      patch "#{path}/#{manual.id}", params: { assignee_id: outsider.id }, headers: member.create_new_auth_token, as: :json
      expect(manual.reload.assignee).to eq(outsider)
    end

    it 'is cleared from open sales, and kept in closed ones, when the person leaves the inbox' do
      linked.update!(assignee: member)
      manual.update!(assignee: member)
      closed = create(:opportunity, account: account, inbox_id: inbox.id, assignee: member, status: 'won', closed_at: Time.current,
                                    pipeline_stage: account.pipeline_stages.find_by!(system_key: 'won'))

      perform_enqueued_jobs(only: Opportunities::UnassignRemovedMembersJob) { inbox.remove_members([member.id]) }

      expect(linked.reload.assignee).to be_nil
      expect(manual.reload.assignee).to eq(member)
      expect(closed.reload.assignee).to eq(member)
    end
  end

  it 'does not add queries per sale for an agent' do
    count_queries = lambda do
      total = 0
      counter = ->(*, payload) { total += 1 unless payload[:name].to_s.match?(/SCHEMA|TRANSACTION/) }
      headers = member.create_new_auth_token
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { get "#{path}/board", headers: headers }
      total
    end
    count_queries.call
    before = count_queries.call
    8.times do
      chat = create(:conversation, account: account, inbox: inbox)
      create(:message, account: account, inbox: inbox, conversation: chat, sender: chat.contact)
      create(:opportunity, account: account, contact: chat.contact, conversation: chat, inbox_id: inbox.id, pipeline_stage: stage)
    end

    expect(count_queries.call).to be <= before
  end
end
