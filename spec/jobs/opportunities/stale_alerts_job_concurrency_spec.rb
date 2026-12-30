require 'rails_helper'

RSpec.describe Opportunities::StaleAlertsJob, type: :model do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  it 'alerts once when two workers reach the same sale' do
    account = create(:account)
    account.enable_features!('sales_pipeline')
    user = create(:user, account: account, role: :administrator)
    stage = travel_to(1.month.ago) { create(:pipeline_stage, account: account, stale_after_days: 5) }
    create(:opportunity, account: account, pipeline_stage: stage, assignee: user, stage_entered_at: 5.days.ago - 1.minute)
    ActiveRecord::Base.connection_pool.release_connection
    start = Queue.new
    workers = Array.new(2) do
      Thread.new do
        start.pop
        ActiveRecord::Base.connection_pool.with_connection { described_class.perform_now(account.id) }
      end
    end
    2.times { start << true }
    workers.each(&:value)

    expect(Notification.opportunity_stale.count).to eq(1)
  end
end
