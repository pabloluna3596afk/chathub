require 'rails_helper'

RSpec.describe Shopify::Installation do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:old_shop) { 'old-store.myshopify.com' }
  let(:new_shop) { 'new-store.myshopify.com' }
  let(:credentials) do
    { 'access_token' => 'new-token', 'refresh_token' => 'new-refresh', 'scope' => 'read_customers,read_orders',
      'access_token_expires_at' => 1.day.from_now.to_i, 'refresh_token_expires_at' => 30.days.from_now.to_i }
  end

  around do |example|
    with_modified_env('ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => 'shopify-test-primary',
                      'ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY' => 'shopify-test-deterministic',
                      'ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT' => 'shopify-test-salt') do
      key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-test-primary'))
      provider = ActiveRecord::Encryption::KeyProvider.new([key])
      ActiveRecord::Encryption.with_encryption_context(key_provider: provider) { example.run }
    end
  end

  before do
    [account, other_account].each { |item| item.enable_features!('shopify_integration') }
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
  end

  describe '.connect!' do
    it 'connects the same store again as a success' do
      hook = create(:integrations_hook, :shopify, account: account, reference_id: old_shop)
      expect(described_class.connect!(account: account, shop: old_shop, credentials: credentials)).to eq(hook)
    end

    it 'connects a new store when the account only has a disconnected store' do
      hook = create(:integrations_hook, :shopify, account: account, reference_id: old_shop, status: :disabled)

      result = described_class.connect!(account: account, shop: new_shop, credentials: credentials)

      expect(result.id).to eq(hook.id)
      expect(result.reference_id).to eq(new_shop)
      expect(result).to be_enabled
      expect(result.access_token).to eq('new-token')
    end

    it 'does not let a late uninstall of the old store disconnect the new one' do
      hook = create(:integrations_hook, :shopify, account: account, reference_id: old_shop, status: :disabled)
      described_class.connect!(account: account, shop: new_shop, credentials: credentials)

      expect(Integrations::Hook.find_by(app_id: 'shopify', reference_id: old_shop)).to be_nil
      expect(hook.reload).to be_enabled
    end

    it 'frees a store left disabled by another account' do
      create(:integrations_hook, :shopify, account: other_account, reference_id: new_shop, status: :disabled)

      result = described_class.connect!(account: account, shop: new_shop, credentials: credentials)

      expect(result.account_id).to eq(account.id)
      expect(result.reference_id).to eq(new_shop)
    end

    it 'refuses a store that is active in another account with a specific reason' do
      create(:integrations_hook, :shopify, account: other_account, reference_id: new_shop, status: :enabled)

      expect { described_class.connect!(account: account, shop: new_shop, credentials: credentials) }
        .to raise_error(described_class::Conflict) { |error| expect(error.code).to eq(:shop_in_use) }
    end

    it 'asks before replacing an active store of the same account' do
      create(:integrations_hook, :shopify, account: account, reference_id: old_shop, status: :enabled)

      expect { described_class.connect!(account: account, shop: new_shop, credentials: credentials) }
        .to raise_error(described_class::Conflict) { |error| expect(error.code).to eq(:replace_required) }
    end

    it 'replaces an active store when confirmed, dropping the old store data' do
      hook = create(:integrations_hook, :shopify, account: account, reference_id: old_shop, status: :enabled)

      result = described_class.connect!(account: account, shop: new_shop, credentials: credentials, replace: true)

      expect(result.id).to eq(hook.id)
      expect(result.reference_id).to eq(new_shop)
      expect(result.access_token).to eq('new-token')
      expect(result).to be_enabled
    end
  end
end
