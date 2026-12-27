require 'rails_helper'

RSpec.describe Account, type: :model do
  let(:plan) do
    Plan.create!(name: 'Shared pool', slug: 'shared-pool', monthly_messages: 2, captain_copilot_responses: nil,
                 limits: { 'monthly_messages' => nil })
  end
  let(:account) { create(:account, plan: plan) }

  describe 'Copilot sharing the response allowance' do
    it 'allows and counts a reservation when the shared pool is unlimited' do
      expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(ChatwootApp.max_limit)

      expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(true)
      expect(account.current_usage_period.reload.copilot_responses_consumed).to eq(1)
      expect(account.usage_limits.dig(:captain, :responses, :consumed)).to eq(1)
    end

    it 'refunds an unlimited shared-pool reservation only once after failure' do
      reservation_id = SecureRandom.uuid
      expect(account.reserve_captain_ai_usage!(bucket: :copilot, reservation_id: reservation_id)).to be(true)

      expect(account.release_captain_ai_usage!(bucket: :copilot, reservation_id: reservation_id)).to be(true)
      expect(account.release_captain_ai_usage!(bucket: :copilot, reservation_id: reservation_id)).to be(false)
      expect(account.current_usage_period.reload.copilot_responses_consumed).to eq(0)
    end

    it 'still enforces a finite shared pool across customer replies and Copilot' do
      plan.update!(limits: {})

      expect(account.reserve_captain_ai_usage!(bucket: :captain_responses)).to be(true)
      expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(true)
      expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(false)
      expect(account.usage_limits.dig(:captain, :responses)).to include(consumed: 2, current_available: 0)
    end
  end
end
