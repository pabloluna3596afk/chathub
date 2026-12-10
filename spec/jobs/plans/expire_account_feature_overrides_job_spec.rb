require 'rails_helper'

RSpec.describe Plans::ExpireAccountFeatureOverridesJob do
  it 'removes expired overrides and restores the plan feature state' do
    plan = Plan.create!(name: 'Feature plan', slug: 'feature-plan', feature_keys: ['automations'])
    account = create(:account, plan: plan)
    override = AccountFeatureOverride.create!(
      account: account, created_by: create(:user), feature_key: 'automations', enabled: false,
      reason: 'Temporary exception', expires_at: 1.minute.from_now
    )

    expect(account.reload).not_to be_feature_automations
    expect(account).not_to be_feature_delayed_automations

    travel_to override.expires_at, with_usec: true do
      described_class.perform_now
    end

    expect(AccountFeatureOverride.exists?(override.id)).to be(false)
    expect(account.reload).to be_feature_automations
    expect(account).to be_feature_delayed_automations
  end

  it 'does not touch accounts whose exceptions are current or have no expiration' do
    plan = Plan.create!(name: 'Feature plan', slug: 'feature-plan', feature_keys: ['automations'])
    current_account = create(:account, plan: plan)
    legacy_account = create(:account, plan: plan)
    [current_account, legacy_account].each do |account|
      AccountFeatureOverride.create!(account: account, created_by: create(:user), feature_key: 'automations',
                                     enabled: false, reason: 'Agreement', expires_at: 1.day.from_now)
    end
    # These persisted rows predate the expiration requirement.
    legacy_account.account_feature_overrides.sole.update_columns(expires_at: nil) # rubocop:disable Rails/SkipsModelValidations

    expect(Plans::AccountFeatureSync).not_to receive(:call)
    described_class.perform_now

    expect(AccountFeatureOverride.count).to eq(2)
    expect(current_account.reload).not_to be_feature_automations
    expect(legacy_account.reload).not_to be_feature_automations
  end

  it 'is idempotent when the scheduled run is repeated' do
    plan = Plan.create!(name: 'Feature plan', slug: 'feature-plan', feature_keys: ['automations'])
    account = create(:account, plan: plan)
    override = AccountFeatureOverride.create!(account: account, created_by: create(:user), feature_key: 'automations',
                                              enabled: false, reason: 'Agreement', expires_at: 1.minute.from_now)

    travel_to override.expires_at + 1.second do
      described_class.perform_now
      expect(account.reload).to be_feature_automations
      expect(Plans::AccountFeatureSync).not_to receive(:call)

      described_class.perform_now
    end
  end
end
