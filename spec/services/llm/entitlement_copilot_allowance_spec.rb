require 'rails_helper'

RSpec.describe Llm::Entitlement do
  let(:account) { create(:account) }

  before do
    put_account_on_plan(account, monthly_messages: 1, used: 1, captain_copilot_responses: nil)
    account.enable_features!(:captain_integration)
  end

  it 'allows Copilot extras after the shared plan allowance is exhausted' do
    account.grant_extra_balance!(bucket: :copilot, units: 2, source: :courtesy, expires_at: 1.day.from_now)

    entitlement = described_class.new(account: account, feature: 'copilot').call
    reserved = account.reserve_captain_ai_usage!(bucket: :copilot, reservation_id: 'copilot-extra')

    expect(reserved).to be(true)
    expect(entitlement).to include(allowed: true, remaining: 2)
  end

  it 'does not offer Captain response extras to a Copilot reservation' do
    account.grant_extra_balance!(bucket: :captain_responses, units: 2, source: :courtesy, expires_at: 1.day.from_now)

    entitlement = described_class.new(account: account, feature: 'copilot').call
    reserved = account.reserve_captain_ai_usage!(bucket: :copilot, reservation_id: 'wrong-extra')

    expect(reserved).to be(false)
    expect(entitlement).to include(allowed: false, remaining: 0, reason: :usage_limit_reached)
  end

  it 'reports only shared plan units and Copilot extras, without converting extras from other buckets' do
    account.current_usage_period.update!(responses_consumed: 0)
    copilot_extra = account.grant_extra_balance!(bucket: :copilot, units: 2, source: :courtesy, expires_at: 1.day.from_now)
    captain_extra = account.grant_extra_balance!(bucket: :captain_responses, units: 4, source: :courtesy, expires_at: 1.day.from_now)

    expect(account.usage_limits.dig(:captain, :copilot)).to include(total_count: nil, current_available: 3, extra_available: 2)
    expect(described_class.new(account: account, feature: 'copilot').call).to include(allowed: true, remaining: 3)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot, units: 3, reservation_id: 'mixed')).to be(true)
    expect(account.current_usage_period.reload).to have_attributes(responses_consumed: 0, copilot_responses_consumed: 1)
    expect([copilot_extra.reload.units_remaining, captain_extra.reload.units_remaining]).to eq([0, 4])
    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(0)
    expect(account.copilot_responses_available?).to be(false)
  end

  it 'reserves and refunds mixed plan and extra units only once per receipt' do
    account.current_usage_period.update!(responses_consumed: 0)
    extra = account.grant_extra_balance!(bucket: :copilot, units: 1, source: :courtesy, expires_at: 1.day.from_now)

    expect(account.reserve_captain_ai_usage!(bucket: :copilot, units: 2, reservation_id: 'mixed')).to be(true)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot, units: 2, reservation_id: 'mixed')).to be(true)
    expect(account.current_usage_period.reload.copilot_responses_consumed).to eq(1)
    expect(extra.reload.units_remaining).to eq(0)
    expect(account.release_captain_ai_usage!(bucket: :copilot, reservation_id: 'mixed')).to be(true)
    expect(account.release_captain_ai_usage!(bucket: :copilot, reservation_id: 'mixed')).to be(false)
    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(2)
  end

  it 'keeps a configured Copilot allowance separate from Captain responses' do
    account.plan.update!(captain_copilot_responses: 2)
    account.grant_extra_balance!(bucket: :copilot, units: 1, source: :courtesy, expires_at: 1.day.from_now)

    expect(account.usage_limits.dig(:captain, :copilot)).to include(total_count: 2, current_available: 3)
    expect(described_class.new(account: account, feature: 'copilot').call).to include(allowed: true, remaining: 3)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot, units: 3)).to be(true)
    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(0)
    expect(account.current_usage_period.reload.responses_consumed).to eq(1)
  end

  it 'preserves a zero Copilot plan limit while allowing its own valid extras' do
    account.plan.update!(captain_copilot_responses: 0)
    expect(account.usage_limits.dig(:captain, :copilot)).to include(total_count: 0, current_available: 0)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(false)

    account.grant_extra_balance!(bucket: :copilot, units: 1, source: :courtesy, expires_at: 1.day.from_now)
    expect(described_class.new(account: account, feature: 'copilot').call).to include(allowed: true, remaining: 1)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(true)
  end

  it 'excludes expired Copilot extras and balances belonging to another account' do
    extra = account.grant_extra_balance!(bucket: :copilot, units: 2, source: :courtesy, expires_at: 1.hour.from_now)
    create(:account).grant_extra_balance!(bucket: :copilot, units: 2, source: :courtesy, expires_at: 1.day.from_now)

    travel_to(extra.reload.expires_at, with_usec: true) do
      expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(0)
      expect(described_class.new(account: account, feature: 'copilot').call).to include(allowed: false, remaining: 0)
      expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(false)
    end
  end

  it 'leaves legacy accounts without a plan unmetered' do
    legacy = create(:account)
    legacy.enable_features!(:captain_integration)

    expect(legacy.usage_limits.dig(:captain, :copilot, :current_available)).to eq(ChatwootApp.max_limit)
    expect(described_class.new(account: legacy, feature: 'copilot').call).to include(allowed: true, remaining: ChatwootApp.max_limit)
    expect(legacy.reserve_captain_ai_usage!(bucket: :copilot)).to be(true)
    expect(legacy.account_plan_usages).to be_empty
  end

  it 'preserves the existing maximum-limit sentinel for explicitly unlimited Copilot' do
    account.plan.update!(limits: { captain_copilot_responses: nil })

    expect(account.usage_limits.dig(:captain, :copilot)).to include(total_count: ChatwootApp.max_limit, current_available: ChatwootApp.max_limit)
    expect(described_class.new(account: account, feature: 'copilot').call).to include(allowed: true, remaining: ChatwootApp.max_limit)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot)).to be(true)
    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(ChatwootApp.max_limit - 1)
  end

  it 'rejects an oversized reservation without consuming plan or extra units' do
    account.current_usage_period.update!(responses_consumed: 0)
    extra = account.grant_extra_balance!(bucket: :copilot, units: 1, source: :courtesy, expires_at: 1.day.from_now)

    expect(account.usage_limits.dig(:captain, :copilot, :current_available)).to eq(2)
    expect(account.reserve_captain_ai_usage!(bucket: :copilot, units: 3)).to be(false)
    expect(extra.reload.units_remaining).to eq(1)
    expect(account.current_usage_period.reload.copilot_responses_consumed).to eq(0)
    expect(account.current_usage_period.ai_usage_reservations).to be_empty
  end
end
