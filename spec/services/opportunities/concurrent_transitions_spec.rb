require 'rails_helper'

RSpec.describe 'Concurrent opportunity transitions', type: :model do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  it 'serializes two agents dragging the same sale and preserves both history entries' do
    account = create(:account)
    first_stage = create(:pipeline_stage, :new, account: account)
    stages = [create(:pipeline_stage, account: account, position: 1), create(:pipeline_stage, account: account, position: 2)]
    users = create_list(:user, 2, account: account)
    opportunity = create(:opportunity, account: account, pipeline_stage: first_stage, amount: 123.45)
    ActiveRecord::Base.connection_pool.release_connection
    ready = Queue.new
    start = Queue.new
    workers = stages.zip(users).map do |stage, user|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          stale_copy = Opportunity.find(opportunity.id)
          ready << true
          start.pop
          Opportunities::MoveService.new(opportunity: stale_copy, stage: stage, user: user, reason: 'drag').perform
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    workers.each(&:value)

    changes = opportunity.stage_changes.order(:id).to_a
    expect(changes.size).to eq(2)
    expect(changes.first.from_stage_id).to eq(first_stage.id)
    expect(changes.last.from_stage_id).to eq(changes.first.to_stage_id)
    expect(changes.map(&:user_id)).to match_array(users.map(&:id))
    expect(opportunity.reload).to have_attributes(pipeline_stage_id: changes.last.to_stage_id, amount: BigDecimal('123.45'), currency: 'USD')
  end

  it 'keeps only one open sale when creation races with reopening for the same contact' do
    account = create(:account)
    contact = create(:contact, account: account)
    stage = create(:pipeline_stage, :new, account: account)
    won = create(:pipeline_stage, :won, account: account)
    closed = create(:opportunity, account: account, contact: contact, pipeline_stage: won, status: 'won', closed_at: Time.current)
    ActiveRecord::Base.connection_pool.release_connection
    start = Queue.new
    workers = [:create, :reopen].map do |action|
      Thread.new do
        start.pop
        ActiveRecord::Base.connection_pool.with_connection do
          if action == :create
            Opportunities::CreateService.new(account: account, contact: contact, attributes: {}).perform
          else
            Opportunities::MoveService.new(opportunity: Opportunity.find(closed.id), stage: stage, reason: 'reopened').perform
          end
          :ok
        rescue CustomExceptions::OpenOpportunityExists
          :conflict
        end
      end
    end
    2.times { start << true }

    expect(workers.map(&:value)).to contain_exactly(:ok, :conflict)
    expect(account.opportunities.open.where(contact: contact).count).to eq(1)
    expect(closed.reload).to be_persisted
  end
end
