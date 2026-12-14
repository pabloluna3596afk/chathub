require 'rails_helper'

RSpec.describe ContactOwners::RoutingService, :real_redis do
  let(:plan) { Plan.create!(name: 'Owner capacity', slug: SecureRandom.hex(8), feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: true) }
  let(:owner) { create(:user, account: account) }
  let(:other) { create(:user, account: account) }
  let(:contact) { create(:contact, account: account, assigned_agent_id: owner.id) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:occupied) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: owner) }

  before do
    account.enable_features!('contact_owner', 'assignment_v2', 'advanced_assignment')
    create(:inbox_member, inbox: inbox, user: owner)
    create(:inbox_member, inbox: inbox, user: other)
    [owner, other].each do |user|
      OnlineStatusTracker.update_presence(account.id, 'User', user.id)
      OnlineStatusTracker.set_status(account.id, user.id, 'online')
    end
  end

  it 'overrides exhausted real capacity and Redis rate limits under Enterprise balanced assignment' do
    policy = create(:assignment_policy, account: account, assignment_order: :balanced, fair_distribution_limit: 1)
    create(:inbox_assignment_policy, inbox: inbox, assignment_policy: policy)
    capacity = create(:agent_capacity_policy, account: account)
    create(:inbox_capacity_limit, agent_capacity_policy: capacity, inbox: inbox, conversation_limit: 1)
    account.account_users.find_by!(user: owner).update!(agent_capacity_policy: capacity)
    limiter = AutoAssignment::RateLimiter.new(inbox: inbox, agent: owner)
    limiter.track_assignment(occupied)
    expect(limiter.within_limit?).to be(false)
    expect(Enterprise::AutoAssignment::CapacityService.new.agent_has_capacity?(owner, inbox)).to be(false)
    expect(AutoAssignment::AssignmentService.new(inbox: inbox).send(:find_available_agent, conversation)).to eq(other)
    described_class.new(conversation).incoming
    expect(conversation.reload.assignee).to eq(owner)
    expect(conversation.contact_owner_routing.state).to eq('assigned')
  end

  it 'overrides a real exhausted legacy inbox capacity limit' do
    account.disable_features!('assignment_v2')
    inbox.update!(auto_assignment_config: { max_assignment_limit: 1 })
    occupied
    expect(inbox.member_ids_with_assignment_capacity).not_to include(owner.id)
    described_class.new(conversation).incoming
    expect(conversation.reload.assignee).to eq(owner)
  end
end
