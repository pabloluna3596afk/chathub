require 'rails_helper'

RSpec.describe Account do
  self.use_transactional_tests = false

  include_context 'with an empty database after the example'

  let!(:account) do
    create(:account).tap do |record|
      put_account_on_plan(record, monthly_messages: 1, used: 1, captain_copilot_responses: nil)
      record.grant_extra_balance!(bucket: :copilot, units: 1, source: :courtesy, expires_at: 1.day.from_now)
    end
  end

  it 'reserves the last Copilot extra only once across two workers' do
    ready = Queue.new
    start = Queue.new
    attempts = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          record = described_class.find(account.id)
          ready << record.usage_limits.dig(:captain, :copilot, :current_available)
          start.pop
          record.reserve_captain_ai_usage!(bucket: :copilot)
        end
      end
    end
    expect(Array.new(2) { ready.pop }).to eq([1, 1])
    2.times { start << true }

    expect(attempts.map(&:value).count(true)).to eq(1)
    expect(account.extra_available(:copilot)).to eq(0)
    expect(account.current_usage_period.ai_usage_reservations.count).to eq(1)
    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(0)
  ensure
    attempts&.each { |attempt| attempt.kill if attempt.alive? }
    ActiveRecord::Base.connection_pool.release_connection
  end
end
