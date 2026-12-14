require 'rails_helper'
require 'timeout'

RSpec.describe ContactOwners::RoutingService, :real_redis do
  self.use_transactional_tests = false

  include_context 'with an empty database after the example'

  let(:plan) { Plan.create!(name: 'Owner concurrency', slug: SecureRandom.hex(8), feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan, settings: { contact_owner_offline_policy: 'reserve' }) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:owner) { create(:user, account: account) }
  let(:other) { create(:user, account: account) }
  let(:contact) { create(:contact, account: account, assigned_agent_id: owner.id) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  before do
    account.enable_features!('contact_owner')
    create(:inbox_member, inbox: inbox, user: owner)
    create(:inbox_member, inbox: inbox, user: other)
    OnlineStatusTracker.set_status(account.id, owner.id, 'offline')
  end

  after do
    Current.reset
  end

  it 'serializes two incoming workers into one reservation with actual PostgreSQL row locks' do
    id = conversation.id
    entered = Queue.new
    release = Queue.new
    second_pid = Queue.new
    first = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        record = Conversation.find(id)
        record.with_lock do
          entered << true
          release.pop
          described_class.new(record).incoming
        end
      end
    end
    Timeout.timeout(10) { entered.pop }
    second = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        second_pid << connection.select_value('SELECT pg_backend_pid()')
        described_class.new(Conversation.find(id)).incoming
      end
    end
    Timeout.timeout(10) do
      pid = second_pid.pop
      loop do
        break if ActiveRecord::Base.connection.select_value("SELECT cardinality(pg_blocking_pids(#{Integer(pid)}))").positive?

        sleep 0.01
      end
    end
    release << true
    [first, second].each(&:value)
    expect(ContactOwnerRouting.where(conversation_id: id).count).to eq(1)
    expect(conversation.reload.contact_owner_routing.state).to eq('reserved')
  ensure
    [first, second].compact.each { |worker| worker.kill if worker.alive? }
    [first, second].compact.each(&:join)
  end

  it 'allows just one of two presence recovery workers to assign and consume the reservation' do
    described_class.new(conversation).incoming
    token = conversation.contact_owner_routing.token
    conversation.contact_owner_routing.update!(expires_at: 1.minute.ago)
    OnlineStatusTracker.update_presence(account.id, 'User', owner.id)
    OnlineStatusTracker.set_status(account.id, owner.id, 'online')
    id = conversation.id
    workers = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          described_class.new(Conversation.find(id)).recover(token)
        end
      end
    end
    workers.each(&:value)
    expect(conversation.reload.assignee).to eq(owner)
    expect(conversation.contact_owner_routing.state).to eq('assigned')
    expect(enqueued_jobs.count { |job| job[:job] == EventDispatcherJob && job[:args][0] == 'assignee.changed' }).to eq(1)
  end

  it 'keeps a manual takeover while a stale expiry worker waits on the SQL lock' do
    described_class.new(conversation).incoming
    token = conversation.contact_owner_routing.token
    id = conversation.id
    worker = nil
    conversation.with_lock do
      worker = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          described_class.new(Conversation.find(id)).recover(token)
        end
      end
      Conversations::AssignmentService.new(conversation: conversation, assignee_id: other.id).perform
    end
    worker.value
    expect(conversation.reload.assignee).to eq(other)
    expect(conversation.contact_owner_reservation).to be_nil
  end

  it 'keeps the same reservation while V1, V2 and an automation compete in real workers' do
    described_class.new(conversation).incoming
    token = conversation.contact_owner_routing.token
    inbox.update!(enable_auto_assignment: true)
    OnlineStatusTracker.update_presence(account.id, 'User', other.id)
    OnlineStatusTracker.set_status(account.id, other.id, 'online')
    rule = create(:automation_rule, account: account, actions: [
                    { action_name: 'assign_agent', action_params: [other.id] },
                    { action_name: 'add_label', action_params: ['race-continued'] }
                  ])
    id = conversation.id
    inbox_id = inbox.id
    other_id = other.id
    operations = [
      -> { AutoAssignment::AgentAssignmentService.new(conversation: Conversation.find(id), allowed_agent_ids: [other_id]).perform },
      -> { AutoAssignment::AssignmentService.new(inbox: Inbox.find(inbox_id)).perform_bulk_assignment },
      -> { AutomationRules::ActionService.new(rule, account, Conversation.find(id)).perform }
    ]
    workers = operations.map do |operation|
      Thread.new { ActiveRecord::Base.connection_pool.with_connection { operation.call } }
    end
    workers.each(&:value)
    expect(conversation.reload).to have_attributes(assignee_id: nil)
    expect(conversation.contact_owner_routing).to have_attributes(token: token, state: 'reserved')
    expect(conversation.label_list).to include('race-continued')
  end
end
