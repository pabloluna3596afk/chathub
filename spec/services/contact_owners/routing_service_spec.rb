require 'rails_helper'

RSpec.describe ContactOwners::RoutingService, :real_redis do
  let(:plan) { Plan.create!(name: 'Owner routing', slug: SecureRandom.hex(8), max_inboxes: 3, feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan, settings: { contact_owner_offline_policy: 'reserve' }) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:owner) { create(:user, account: account) }
  let(:other) { create(:user, account: account) }
  let(:contact) { create(:contact, account: account, assigned_agent_id: owner.id) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:service) { described_class.new(conversation) }

  before do
    account.enable_features!('contact_owner')
    account.disable_features!('assignment_v2')
    create(:inbox_member, inbox: inbox, user: owner)
    create(:inbox_member, inbox: inbox, user: other)
    OnlineStatusTracker.set_status(account.id, owner.id, 'offline')
  end

  it 'defers creation until the first channel message identifies its direction' do
    expect(conversation.contact_owner_routing.state).to eq('awaiting_input')
    expect(conversation.assignee).to be_nil
  end

  it 'routes a real incoming channel message before a V1 assignment or conversation automation can win' do
    inbox.update!(enable_auto_assignment: true)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    OnlineStatusTracker.set_status(account.id, other.id, 'online')
    OnlineStatusTracker.update_presence(account.id, 'User', other.id)
    expect(conversation.assignee).to be_nil
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact, message_type: :incoming)
    expect(conversation.reload.assignee).to eq(owner)
    expect(conversation.contact_owner_routing.state).to eq('assigned')
  end

  it 'routes always on a real incoming message in V2 even without any online agents' do
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    account.enable_features!('assignment_v2')
    inbox.update!(enable_auto_assignment: true)
    create(:inbox_assignment_policy, inbox: inbox, assignment_policy: create(:assignment_policy, account: account, enabled: true))
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact, message_type: :incoming)
    expect(conversation.reload.assignee).to eq(owner)
    expect(AutoAssignment::AssignmentService.new(inbox: inbox).perform_bulk_assignment).to eq(0)
  end

  it 'reopens through the real incoming channel callback with owner priority' do
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    conversation.update!(assignee: other, status: :resolved)
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact, message_type: :incoming)
    expect(conversation.reload).to have_attributes(status: 'open', assignee: owner)
  end

  it 'assigns an online owner with inbox auto assignment off and no capacity candidates' do
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    allow(inbox).to receive(:member_ids_with_assignment_capacity).and_return([])
    service.incoming
    expect(conversation.reload.assignee).to eq(owner)
    expect(conversation.contact_owner_reservation).to be_nil
  end

  it 'reserves for five minutes without extending the episode on another incoming message' do
    freeze_time do
      service.incoming
      row = conversation.reload.contact_owner_routing
      expect(row.expires_at).to eq(5.minutes.from_now)
      original = row.attributes.slice('token', 'expires_at')
      travel 2.minutes
      service.incoming
      expect(row.reload.attributes.slice('token', 'expires_at')).to eq(original)
      expect(conversation.contact_owner_reservation).to eq(owner_id: owner.id, expires_at: row.expires_at.iso8601)
    end
  end

  it 'honors auto_offline false using the existing presence semantics' do
    account.account_users.find_by!(user: owner).update!(auto_offline: false)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    service.incoming
    expect(conversation.reload.assignee).to eq(owner)
  end

  it 'assigns an offline owner with always even when there are no available agents' do
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload.assignee).to eq(owner)
  end

  it 'uses normal routing for the normal offline policy' do
    account.update!(settings: { contact_owner_offline_policy: 'normal' })
    service.incoming
    expect(conversation.reload.assignee).to be_nil
    expect(conversation.contact_owner_routing.state).to eq('normal')
  end

  it 'never steals an open conversation assigned to a human' do
    conversation.update!(assignee: other)
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload.assignee).to eq(other)
  end

  it 'reconsiders a historical assignee on an incoming reopening' do
    conversation.update!(assignee: other)
    conversation.resolved!
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload).to have_attributes(status: 'open', assignee: owner)
  end

  it 'keeps a manual reopening with its selected human' do
    conversation.update!(assignee: other, status: :resolved)
    conversation.open!
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload.assignee).to eq(other)
  end

  it 'never assigns to an owner removed from the inbox' do
    inbox.inbox_members.find_by!(user: owner).destroy!
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload.assignee).to be_nil
    expect(conversation.contact_owner_routing.state).to eq('normal')
  end

  it 'never assigns to an unconfirmed owner' do
    owner.update!(confirmed_at: nil)
    service.incoming
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
  end

  it 'never assigns to an owner removed from the account' do
    account.account_users.find_by!(user: owner).destroy!
    service.incoming
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
  end

  it 'keeps the explicit team access boundary' do
    team = create(:team, account: account, allow_auto_assign: false)
    conversation.update!(team: team)
    conversation.contact_owner_routing.destroy!
    conversation.reload
    account.update!(settings: { contact_owner_offline_policy: 'always' })
    service.incoming
    expect(conversation.reload).to have_attributes(assignee: nil, team: team)
    expect(conversation.contact_owner_routing.state).to eq('normal')
  end

  it 'keeps a bot in control until handoff, then reserves' do
    bot = create(:agent_bot, account: account)
    conversation.update!(status: :pending, ai_assignee: bot)
    service.incoming
    expect(conversation.reload.ai_assignee).to eq(bot)
    conversation.bot_handoff!
    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil, assignee: nil)
    expect(conversation.contact_owner_routing.state).to eq('reserved')
  end

  it 'keeps an active Flow in control' do
    flow = Flow.create!(account: account, name: 'Active flow')
    FlowRun.create!(account: account, conversation: conversation, flow: flow)
    service.incoming
    expect(conversation.reload.contact_owner_routing.state).to eq('awaiting_input')
    expect(conversation.assignee).to be_nil
  end

  it 'releases an outbound conversation without applying owner priority' do
    service.outgoing(human: true)
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
    expect(conversation.assignee).to be_nil
  end

  it 'does not mistake an automatic welcome reply for the human outbound direction' do
    expect(conversation.contact_owner_routing.state).to eq('awaiting_input')
    service.outgoing(human: false)
    expect(conversation.reload.contact_owner_routing.state).to eq('awaiting_input')
    service.incoming
    expect(conversation.reload.contact_owner_routing.state).to eq('reserved')
  end

  it 'invalidates a reservation when a human responds without changing assignee' do
    service.incoming
    token = conversation.contact_owner_routing.token
    service.outgoing(human: true)
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.state).to eq('manual')
    expect(conversation.assignee).to be_nil
  end

  it 'invalidates on the real human response transaction before a presence job can claim it' do
    service.incoming
    token = conversation.contact_owner_routing.token
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: other, message_type: :outgoing)
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.state).to eq('manual')
    expect(conversation.assignee).to be_nil
  end

  it 'keeps a reservation when the human writes only a private note' do
    service.incoming
    token = conversation.contact_owner_routing.token
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: other, message_type: :outgoing, private: true)
    expect(conversation.reload.contact_owner_routing).to have_attributes(state: 'reserved', token: token)
  end

  it 'ignores stale jobs after a manual takeover' do
    service.incoming
    token = conversation.contact_owner_routing.token
    Conversations::AssignmentService.new(conversation: conversation, assignee_id: other.id).perform
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    service.recover(token)
    expect(conversation.reload.assignee).to eq(other)
    expect(conversation.contact_owner_reservation).to be_nil
  end

  it 'invalidates on close and ignores a previous episode token after reopening' do
    service.incoming
    token = conversation.contact_owner_routing.token
    conversation.resolved!
    service.incoming
    current_token = conversation.reload.contact_owner_routing.token
    expect(current_token).not_to eq(token)
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.token).to eq(current_token)
  end

  it 'releases after master off without assigning the old owner' do
    service.incoming
    token = conversation.contact_owner_routing.token
    account.update!(settings: { contact_owner_enabled: false })
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
    expect(conversation.assignee).to be_nil
  end

  it 'releases after a downgrade without assigning the old owner' do
    service.incoming
    token = conversation.contact_owner_routing.token
    account.update!(plan: nil)
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
    expect(conversation.assignee).to be_nil
  end

  it 'releases a reservation after inbox membership is removed' do
    service.incoming
    token = conversation.contact_owner_routing.token
    inbox.inbox_members.find_by!(user: owner).destroy!
    service.recover(token)
    expect(conversation.reload.contact_owner_reservation).to be_nil
    expect(conversation.assignee).to be_nil
  end

  it 'invalidates the token when a conversation is moved to another inbox' do
    service.incoming
    token = conversation.contact_owner_routing.token
    destination = create(:inbox, account: account, enable_auto_assignment: false)
    conversation.update!(inbox: destination)
    service.recover(token)
    expect(conversation.reload.contact_owner_reservation).to be_nil
    expect(conversation.assignee).to be_nil
  end

  it 'suppresses assignments in a macro called by automation but allows its other actions' do
    service.incoming
    macro = create(:macro, account: account, created_by: other, actions: [
                     { action_name: 'assign_agent', action_params: [other.id] },
                     { action_name: 'add_label', action_params: ['macro-continued'] }
                   ])
    rule = create(:automation_rule, account: account, actions: [{ action_name: 'execute_macro', action_params: [macro.id] }])
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.reload.assignee).to be_nil
    expect(conversation.label_list).to include('macro-continued')
    Macros::ExecutionService.new(macro, conversation, other).perform
    expect(conversation.reload.assignee).to eq(other)
  end

  it 'releases after the contact owner changes' do
    service.incoming
    token = conversation.contact_owner_routing.token
    contact.update!(assigned_agent_id: other.id)
    service.recover(token)
    expect(conversation.reload.contact_owner_routing.state).to eq('normal')
    expect(conversation.assignee).to be_nil
  end

  it 'suppresses only automatic assignment actions, preserving labels and manual macros' do
    service.incoming
    rule = create(:automation_rule, account: account, actions: [
                    { action_name: 'assign_agent', action_params: [other.id] },
                    { action_name: 'add_label', action_params: ['owner-waiting'] }
                  ])
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.reload.assignee).to be_nil
    expect(conversation.label_list).to include('owner-waiting')
    ActionService.new(conversation).assign_agent([other.id])
    expect(conversation.reload.assignee).to eq(other)
  end

  it 'resumes normal rules only once when an offline reservation expires' do
    service.incoming
    token = conversation.contact_owner_routing.token
    travel 6.minutes do
      expect(service).to receive(:resume_normal).once
      2.times { service.recover(token) }
      expect(conversation.reload.contact_owner_routing.state).to eq('normal')
    end
  end

  it 'assigns by normal V1 rules when the offline deadline expires' do
    inbox.update!(enable_auto_assignment: true)
    service.incoming
    token = conversation.contact_owner_routing.token
    OnlineStatusTracker.update_presence(account.id, 'User', other.id)
    OnlineStatusTracker.set_status(account.id, other.id, 'online')
    travel 6.minutes do
      OnlineStatusTracker.update_presence(account.id, 'User', other.id)
      service.recover(token)
      expect(conversation.reload.assignee).to eq(other)
      expect(conversation.contact_owner_reservation).to be_nil
    end
  end

  it 'recovers lost scheduled work through the sweep and fresh presence' do
    service.incoming
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    expect do
      ContactOwners::SweepJob.perform_now(account.id, owner.id)
    end.to have_enqueued_job(ContactOwners::ReservationJob).with(conversation.id, conversation.contact_owner_routing.token)
    ContactOwners::ReservationJob.perform_now(conversation.id, conversation.contact_owner_routing.token)
    expect(conversation.reload.assignee).to eq(owner)
  end

  it 'keeps V1 and V2 away from a reserved conversation' do
    service.incoming
    expect(AutoAssignment::AgentAssignmentService.new(conversation: conversation, allowed_agent_ids: [other.id]).find_assignee).to be_nil
    expect(AutoAssignment::AssignmentService.new(inbox: inbox).send(:assignable?, conversation)).to be(false)
    expect(conversation.reload.assignee).to be_nil
  end

  it 'publishes a top-level reservation in REST, push and webhooks without changing the contact contract' do
    service.incoming
    expect(conversation.push_event_data[:contact_owner_reservation]).to eq(conversation.contact_owner_reservation)
    expect(conversation.webhook_data[:contact_owner_reservation]).to eq(conversation.contact_owner_reservation)
    expect(conversation.webhook_data.dig(:meta, :sender, :assigned_agent_id)).to eq(owner.id)
  end

  it 'renders the actual conversation REST partial with an object while waiting and explicit null after taking it' do
    service.incoming
    payload = JSON.parse(ApplicationController.render(
                           partial: 'api/v1/conversations/partials/conversation',
                           formats: [:json], locals: { conversation: conversation }
                         ))
    expect(payload.fetch('contact_owner_reservation')).to eq(conversation.contact_owner_reservation.stringify_keys)
    Conversations::AssignmentService.new(conversation: conversation, assignee_id: other.id).perform
    payload = JSON.parse(ApplicationController.render(
                           partial: 'api/v1/conversations/partials/conversation',
                           formats: [:json], locals: { conversation: conversation.reload }
                         ))
    expect(payload.fetch('contact_owner_reservation')).to be_nil
  end
end
