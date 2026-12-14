require 'rails_helper'

RSpec.describe Captain::ShopifyCatalogRefreshJob do
  let(:account) { create(:account) }

  before do
    account.enable_features!('captain_integration', 'shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    create(:integrations_hook, :shopify, account: account, settings: {
             'scope' => Shopify::IntegrationHelper::OAUTH_SCOPES.join(','), 'installation_generation' => 'generation'
           })
  end

  it 'syncs once per account for multiple enabled synced assistants' do
    create_list(:captain_assistant, 2, account: account, config: { 'shopify_catalog' => { 'enabled' => true, 'source' => 'synced' } })
    expect { described_class.perform_now }.to have_enqueued_job(Shopify::CatalogSyncJob).exactly(:once)
  end

  it 'does not sync disabled or live assistants' do
    create(:captain_assistant, account: account, config: { 'shopify_catalog' => { 'enabled' => false, 'source' => 'synced' } })
    create(:captain_assistant, account: account, config: { 'shopify_catalog' => { 'enabled' => true, 'source' => 'live' } })
    expect { described_class.perform_now }.not_to have_enqueued_job(Shopify::CatalogSyncJob)
  end

  it 'stops periodic synchronization when the plan loses Shopify' do
    create(:captain_assistant, account: account, config: { 'shopify_catalog' => { 'enabled' => true, 'source' => 'synced' } })
    account.disable_features!('shopify_integration')
    expect { described_class.perform_now }.not_to have_enqueued_job(Shopify::CatalogSyncJob)
  end
end
