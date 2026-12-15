require 'rails_helper'

RSpec.describe AccountContactOwner do
  let(:plan) { Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }

  it 'requires the plan, synchronized flag and account preference' do
    expect(account.contact_owner_enabled?).to be(true)
    expect(account.contact_owner_available?).to be(true)
    account.disable_features!('contact_owner')
    expect(account.contact_owner_available?).to be(false)
    expect(account.contact_owner_enabled?).to be(false)
    account.enable_features!('contact_owner')
    account.update!(settings: { contact_owner_enabled: false })
    expect(account.contact_owner_available?).to be(true)
    expect(account.contact_owner_enabled?).to be(false)
  end

  it 'provides defaults for auto-set and offline routing' do
    expect(account.contact_owner_auto_set?).to be(true)
    expect(account.contact_owner_offline_policy).to eq('normal')
    expect(account.contact_owner_reservation_minutes).to eq(5)
  end

  it 'keeps preferences and ownership through downgrade and upgrade' do
    owner = create(:user, account: account)
    contact = create(:contact, account: account, assigned_agent: owner)
    account.update!(settings: { contact_owner_auto_set: false, contact_owner_offline_policy: 'reserve', contact_owner_reservation_minutes: 7 })
    lower_plan = Plan.create!(name: 'Inicio', slug: 'inicio', feature_keys: ['macros'])
    account.update!(plan: lower_plan)
    account.enable_features!('contact_owner')
    expect(account.contact_owner_available?).to be(false)
    expect(account.contact_owner_enabled?).to be(false)
    expect(contact.reload.assigned_agent).to eq(owner)
    account.update!(plan: plan)
    expect(account.reload.contact_owner_enabled?).to be(true)
    expect(account.contact_owner_auto_set?).to be(false)
    expect(account.contact_owner_reservation_minutes).to eq(7)
  end

  it 'is disabled without a plan or with an empty feature list despite a raw flag' do
    account.update!(plan: nil)
    account.enable_features!('contact_owner')
    expect(account.contact_owner_enabled?).to be(false)
    plan.update!(feature_keys: [])
    account.update!(plan: plan)
    expect(account.contact_owner_enabled?).to be(false)
  end

  it 'rejects enabling an override outside the plan and permits disabling it' do
    account.update!(plan: nil)
    override = account.account_feature_overrides.new(feature_key: 'contact_owner', enabled: true,
                                                     reason: 'Test', expires_at: 1.day.from_now, created_by: create(:user))
    expect(override).not_to be_valid
    override.enabled = false
    expect(override).to be_valid
  end

  it 'honors and expires a disabling override' do
    override = account.account_feature_overrides.create!(feature_key: 'contact_owner', enabled: false,
                                                         reason: 'Test', expires_at: 1.hour.from_now, created_by: create(:user))
    expect(account.reload.contact_owner_enabled?).to be(false)
    expect(account.contact_owner_available?).to be(false)
    travel_to(override.expires_at + 1.second) do
      Plans::AccountFeatureSync.call(account)
      expect(account.reload.contact_owner_enabled?).to be(true)
    end
  end

  {
    contact_owner_enabled: [nil, 'false', 0, []],
    contact_owner_auto_set: [nil, 'true', 1, {}],
    contact_owner_offline_policy: [nil, 'invalid', false],
    contact_owner_reservation_minutes: [nil, '5', 1.5, 0, 1441]
  }.each do |key, invalid_values|
    invalid_values.each do |value|
      it "rejects #{key}=#{value.inspect} at the model boundary" do
        account.settings[key.to_s] = value
        expect(account).not_to be_valid
      end
    end
  end

  it 'adds only the rollout key and flag and is idempotent' do
    plan.update!(feature_keys: ['macros'])
    account.disable_features!('labels')
    task = Rake::Task['plans:rollout_contact_owner']
    with_modified_env DRY_RUN: 'true' do
      task.execute
      expect(plan.reload.feature_keys).to eq(['macros'])
    end
    with_modified_env DRY_RUN: 'false' do
      2.times { task.execute }
    end
    expect(plan.reload.feature_keys).to eq(%w[macros contact_owner])
    expect(account.reload.contact_owner_enabled?).to be(true)
    expect(account.feature_enabled?('labels')).to be(false)
  end

  it 'does not sync a legacy enabling override after downgrade' do
    override = account.account_feature_overrides.create!(feature_key: 'contact_owner', enabled: true,
                                                         reason: 'Test', expires_at: 1.hour.from_now, created_by: create(:user))
    account.update!(plan: Plan.create!(name: 'Inicio', slug: 'inicio', feature_keys: ['macros']))
    expect(override.reload).to be_enabled
    expect(account.reload.contact_owner_enabled?).to be(false)
    expect(account.feature_enabled?('contact_owner')).to be(false)
  end

  it 'previews the same owner flag for an eligible plan whose feature list was empty' do
    plan.update!(feature_keys: [])
    account
    with_modified_env DRY_RUN: 'true' do
      expect { Rake::Task['plans:rollout_contact_owner'].execute }.to output(/account=#{account.id} contact_owner=false -> true/).to_stdout
    end
    expect(plan.reload.feature_keys).to be_empty
    expect(account.reload.contact_owner_enabled?).to be(false)
  end

  it 'keeps a private eligible plan available independently of the master preference' do
    plan.update!(is_public: false)
    account.update!(settings: { contact_owner_enabled: false })

    expect(Plan.catalog).not_to include(plan)
    expect(account.contact_owner_available?).to be(true)
    expect(account.contact_owner_enabled?).to be(false)
  end
end
