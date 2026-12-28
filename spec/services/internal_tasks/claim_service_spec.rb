require 'rails_helper'

RSpec.describe InternalTasks::ClaimService do
  let(:account) { create(:account) }
  let(:creator) { create(:user, account: account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:task) { conversation.internal_tasks.create!(title: 'Call customer', created_by: creator) }

  before do
    create(:inbox_member, inbox: conversation.inbox, user: creator)
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  it 'rejects a claim using an old instance after another agent has claimed' do
    stale_task = InternalTask.find(task.id)
    described_class.new(task: task, user: creator).perform

    expect { described_class.new(task: stale_task, user: agent).perform }
      .to(raise_error { |error| expect(error.class.name).to eq('InternalTasks::AlreadyClaimedError') })
    expect(task.reload.assigned_to).to eq(creator)
  end

  it 'does not replace a new owner when starting with an old unassigned instance' do
    stale_task = InternalTask.find(task.id)
    described_class.new(task: task, user: creator).perform

    InternalTasks::StartService.new(task: stale_task, user: agent).perform

    expect(task.reload).to have_attributes(assigned_to_id: creator.id, status: 'in_progress')
    expect(task.started_at).to be_present
  end

  it 'keeps the original start date when start is retried' do
    InternalTasks::StartService.new(task: task, user: agent).perform
    started_at = task.started_at

    travel 1.minute do
      InternalTasks::StartService.new(task: task, user: agent).perform
    end

    expect(task.reload.started_at).to eq(started_at)
  end

  context 'with simultaneous database connections' do
    self.use_transactional_tests = false
    include_context 'with an empty database after the example'

    it 'gives exactly one agent the task when both claim together' do
      task_id = task.id
      users = [creator, agent]
      ready = Queue.new
      proceed = Queue.new
      threads = users.map do |user|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            contender = InternalTask.find(task_id)
            ready << true
            proceed.pop
            described_class.new(task: contender, user: user).perform
            :claimed
          rescue InternalTasks::AlreadyClaimedError
            :conflict
          end
        end
      end
      users.size.times { ready.pop }
      users.size.times { proceed << true }

      expect(threads.map(&:value)).to contain_exactly(:claimed, :conflict)
      expect(users.map(&:id)).to include(task.reload.assigned_to_id)
    end
  end
end
