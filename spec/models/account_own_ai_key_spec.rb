require 'rails_helper'

RSpec.describe Account do
  let(:account) { create(:account) }

  it 'has no own key by default' do
    expect(account.own_ai_key_configured?).to be(false)
  end

  it 'uses only an enabled OpenAI hook with a nonempty key' do
    hook = build(:integrations_hook, :openai, account: account)
    hook.save!(validate: false)
    expect(account.own_ai_key_configured?).to be(true)
    expect(account.own_ai_key).to eq('api_key')
    hook.update_columns(status: Integrations::Hook.statuses[:disabled]) # rubocop:disable Rails/SkipsModelValidations
    expect(account.own_ai_key_configured?).to be(false)
  end

  it 'does not treat an empty hook key as configured' do
    hook = build(:integrations_hook, :openai, account: account, settings: { api_key: '' })
    hook.save!(validate: false)
    expect(account.own_ai_key_configured?).to be(false)
  end

  context 'when the plan does not carry the own AI key' do
    let(:hook) do
      build(:integrations_hook, :openai, account: account).tap { |built| built.save!(validate: false) }
    end

    before { hook }

    it 'keeps the saved key but does not use it' do
      account.update!(feature_own_ai_key: false)

      expect(account.own_ai_key).to be_nil
      expect(account.own_ai_key_configured?).to be(false)
      expect(hook.reload.settings['api_key']).to eq('api_key')
    end

    it 'serves the saved key again when the plan gets the feature back' do
      account.update!(feature_own_ai_key: false)
      expect(account.own_ai_key).to be_nil

      account.update!(feature_own_ai_key: true)
      expect(account.own_ai_key).to eq('api_key')
    end

    it 'follows a plan change in both directions' do
      plan = Plan.create!(name: 'Dev', slug: 'dev-own-key', feature_keys: %w[captain_integration own_ai_key])
      account.update!(plan: plan)
      Plans::AccountFeatureSync.call(account)
      expect(account.reload.own_ai_key).to eq('api_key')

      plan.update!(feature_keys: %w[captain_integration])
      Plans::AccountFeatureSync.call(account.reload)
      expect(account.reload.own_ai_key).to be_nil

      plan.update!(feature_keys: %w[captain_integration own_ai_key])
      Plans::AccountFeatureSync.call(account.reload)
      expect(account.reload.own_ai_key).to eq('api_key')
    end

    it 'is off by default for an account without a plan, like other plan features' do
      fresh = create(:account)
      expect(fresh.plan).to be_nil
      expect(fresh.feature_enabled?('own_ai_key')).to be(false)
      expect(Plan::FEATURES_BY_KEY['own_ai_key']).to include(group: 'AI', flags: %w[own_ai_key])
    end
  end
end
