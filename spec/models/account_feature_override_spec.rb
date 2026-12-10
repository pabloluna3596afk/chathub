require 'rails_helper'

RSpec.describe AccountFeatureOverride do
  let(:plan) { Plan.create!(name: 'Feature plan', slug: 'feature-plan', feature_keys: ['captain_integration']) }
  let(:account) { create(:account, plan: plan) }
  let(:user) { create(:user) }
  let(:attributes) do
    { account: account, created_by: user, feature_key: 'automations', enabled: true, reason: 'Approved exception', expires_at: 1.day.from_now }
  end

  it 'requires a known catalog key, reason and unique account/key pair' do
    override = described_class.new(attributes)
    expect(override).to be_valid

    override.save!
    duplicate = described_class.new(attributes)
    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:feature_key]).to be_present

    invalid = described_class.new(attributes.merge(feature_key: 'unknown', reason: ''))
    expect(invalid).not_to be_valid
  end

  it 'returns the account feature to its plan when deleted' do
    override = described_class.create!(attributes)
    expect(account.reload.feature_automations?).to be(true)

    override.destroy!
    expect(account.reload.feature_automations?).to be(false)
  end

  it 'allows a per-account override of a base feature' do
    override = described_class.create!(attributes.merge(feature_key: 'inbound_emails', enabled: false))
    Plans::AccountFeatureSync.call(account)

    expect(account.reload).not_to be_feature_inbound_emails
    expect(account.feature_source('inbound_emails')).to eq(:override_off)

    override.destroy!
    account.reset_feature_override_cache!
    Plans::AccountFeatureSync.call(account)
    expect(account.reload).to be_feature_inbound_emails
    expect(account.feature_source('inbound_emails')).to eq(:base)
  end

  it 'requires a future expiration when creating an exception' do
    freeze_time do
      [nil, 1.second.ago, Time.current].each do |expires_at|
        override = described_class.new(attributes.merge(expires_at: expires_at))

        expect(override).not_to be_valid
        expect(override.errors[:expires_at]).to be_present
      end

      expect(described_class.new(attributes)).to be_valid
    end
  end

  it 'does not allow an existing expiration to be removed or moved into the past' do
    override = described_class.create!(attributes)

    expect(override.update(expires_at: nil)).to be(false)
    expect(override.reload.update(expires_at: 1.second.ago)).to be(false)
  end

  it 'preserves legacy exceptions without expiration and allows other attributes to change' do
    override = described_class.create!(attributes)
    # These persisted rows predate the expiration requirement.
    override.update_columns(expires_at: nil) # rubocop:disable Rails/SkipsModelValidations

    expect(override.update(reason: 'Existing agreement')).to be(true)
    expect(described_class.current).to include(override)
    expect(account.reload).to be_feature_automations
    expect(account.feature_source('automations')).to eq(:override_on)
  end
end
