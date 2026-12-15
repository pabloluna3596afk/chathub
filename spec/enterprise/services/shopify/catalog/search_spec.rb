require 'rails_helper'

RSpec.describe Shopify::Catalog::Search do
  let(:account) { create(:account) }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, settings: {
             'scope' => Shopify::IntegrationHelper::OAUTH_SCOPES.join(','), 'installation_generation' => 'generation-1'
           })
  end
  let(:access) { Shopify::Catalog::Access.new(account: account) }
  let(:client) { instance_double(Shopify::Catalog::Client) }
  let(:product) do
    { 'id' => 'gid://shopify/Product/1', 'title' => 'Camisa Azul', 'url' => 'https://ropa.com/products/camisa',
      'product_type' => 'Camisa', 'tags' => ['Algodon'], 'collections' => [{ 'id' => '1', 'title' => 'Verano' }],
      'variants' => [{ 'id' => 'v1', 'title' => 'Azul / M', 'sku' => 'CAM-M', 'price' => '29.90', 'currency' => 'USD',
                       'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'M' }] }] }
  end

  before do
    account.enable_features!('captain_integration', 'shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(Shopify::Catalog::Client).to receive(:new).with(hook: hook).and_return(client)
    allow(client).to receive(:page).and_return(products: [product], cursor: nil, delay: 0, cost: 100, next_cost: 100)
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    hook
  end

  it 'caches live results and preserves prices and variant options' do
    search = described_class.new(access: access, source: 'live')
    first = search.perform(query: 'Camisa')
    second = search.perform(query: 'Camisa')
    expect(first).to include(cached: false, products: [product.merge('variants_truncated' => false)], incomplete: false)
    expect(second).to include(cached: true, updated_at: first[:updated_at])
    expect(client).to have_received(:page).once
  end

  it 'expires the live cache after 60 seconds' do
    search = described_class.new(access: access, source: 'live')
    search.perform(query: 'Camisa')
    travel 61.seconds
    expect(search.perform(query: 'Camisa')[:cached]).to be(false)
    expect(client).to have_received(:page).twice
  end

  it 'does not reuse a cache after reconnection' do
    described_class.new(access: access, source: 'live').perform(query: 'Camisa')
    hook.update!(settings: hook.settings.merge('installation_generation' => 'generation-2'))
    result = described_class.new(access: Shopify::Catalog::Access.new(account: account), source: 'live').perform(query: 'Camisa')
    expect(result[:cached]).to be(false)
    expect(client).to have_received(:page).twice
  end

  it 'bounds product and variant output' do
    variants = Array.new(12) { |index| product['variants'].first.merge('id' => "v#{index}") }
    products = Array.new(10) { |index| product.merge('id' => "p#{index}", 'variants' => variants) }
    allow(client).to receive(:page).and_return(products: products, cursor: nil, delay: 0, cost: 100, next_cost: 100)
    result = described_class.new(access: access, source: 'live').perform(query: 'Camisa')
    expect(result[:products].size).to eq(5)
    expect(result[:products].first['variants'].size).to eq(5)
    expect(result).to include(products_truncated: true, incomplete: false)
    expect(result[:products].first['variants_truncated']).to be(true)
  end

  it 'prioritizes the requested size even when the query also contains the product name' do
    variants = (1..7).map do |number|
      product['variants'].first.merge('id' => "v#{number}", 'sku' => "CAM-#{number}",
                                      'title' => "Azul / #{number}", 'options' => [{ 'name' => 'Size', 'value' => number.to_s }])
    end
    large = product.merge('variants' => variants + product['variants'])
    result = Shopify::Catalog::ProductSerializer.search_result([large], query: 'Camisa Azul M')
    expect(result[:products].first['variants'].pluck('sku')).to eq(['CAM-M'])
  end

  it 'caches incomplete results together with their budget indicators' do
    allow(client).to receive(:page).and_return(products: [], cursor: 'more', delay: 0, cost: 100, next_cost: 100)
    search = described_class.new(access: access, source: 'live')
    first = search.perform(query: 'Camisa')
    second = search.perform(query: 'Camisa')
    expect(first).to include(products: [], incomplete: true, incomplete_reason: 'page_budget', cached: false)
    expect(second).to include(products: [], incomplete: true, incomplete_reason: 'page_budget', cached: true)
    expect(client).to have_received(:page).exactly(3).times
  end

  context 'with synchronization' do
    let(:catalog) { Shopify::Catalog::Synchronization.enqueue(access: access) }
    let(:sync) { Shopify::Catalog::Synchronization.new(catalog: catalog, run: catalog.sync_run) }

    it 'deduplicates sync requests and enqueues once' do
      expect do
        catalog
        Shopify::Catalog::Synchronization.enqueue(access: access)
      end.to have_enqueued_job(Shopify::CatalogSyncJob).exactly(:once)
    end

    it 'publishes a full snapshot and supports SKU, URL and attributes locally' do
      sync.perform
      expect(catalog.reload).to have_attributes(sync_status: 'completed', product_count: 1)
      %w[CAM-M Azul https://ropa.com/products/camisa https://ropa.com/products/camisa?variant=2].each do |query|
        result = described_class.new(access: access, source: 'synced').perform(query: query)
        expect(result[:products]).to eq([product.merge('variants_truncated' => false)])
      end
      expect(client).to have_received(:page).once
    end

    %w[Algodon Verano].each do |query|
      it "does not quote variants from ambiguous general metadata #{query}" do
        sync.perform
        result = described_class.new(access: access, source: 'synced').perform(query: query)
        expect(result).to include(products: [], incomplete: true, incomplete_reason: 'ambiguous_query')
      end
    end

    it 'keeps intermediate pages invisible and defers the next page by the throttle delay' do
      allow(client).to receive(:page).and_return(products: [product], cursor: 'page2', delay: 3)
      expect { sync.perform }.to have_enqueued_job(Shopify::CatalogSyncJob).with(catalog.id, catalog.sync_run, 'page2')
      expect(catalog.reload.sync_status).to eq('syncing')
      expect(described_class.new(access: access, source: 'synced').perform(query: 'Camisa')[:products]).to eq([])
      allow(client).to receive(:page).with(after: 'page2').and_return(products: [], cursor: nil, delay: 0)
      sync.perform(cursor: 'page2')
      expect(catalog.reload.product_count).to eq(1)
    end

    it 'records a recoverable provider error and allows manual resync' do
      allow(client).to receive(:page).and_raise(Shopify::Catalog::Client::Throttled, 'catalog_throttled')
      sync.perform
      expect(catalog.reload).to have_attributes(sync_status: 'failed', error: 'catalog_unavailable')
      expect { Shopify::Catalog::Synchronization.enqueue(access: access) }.to have_enqueued_job(Shopify::CatalogSyncJob)
    end

    it 'searches variants from later pages after publishing the complete copy' do
      allow(client).to receive(:page).with(after: nil).and_return(products: [product], cursor: 'page2', delay: 0)
      sync.perform
      second = product.merge('variants' => [product['variants'].first.merge('id' => 'v2', 'sku' => 'CAM-L', 'title' => 'Azul / L')])
      allow(client).to receive(:page).with(after: 'page2').and_return(products: [second], cursor: nil, delay: 0)
      sync.perform(cursor: 'page2')
      result = described_class.new(access: access, source: 'synced').perform(query: 'CAM-L')
      expect(result[:products].first['variants'].pluck('sku')).to eq(['CAM-L'])
      expect(catalog.reload.product_count).to eq(1)
    end

    it 'does not expose a previous installation snapshot or accept an obsolete job' do
      sync.perform
      hook.update!(settings: hook.settings.merge('installation_generation' => 'generation-2'))
      fresh = Shopify::Catalog::Access.new(account: account)
      expect(described_class.new(access: fresh, source: 'synced').perform(query: 'Camisa')[:products]).to eq([])
      expect { sync.perform }.not_to(change { catalog.reload.product_count })
    end

    it 'purges snapshots and staged products on uninstall' do
      sync.perform
      expect { Shopify::UninstallationService.new(hook: hook).perform }.to change(Shopify::CatalogProduct, :count).from(1).to(0)
      expect(Shopify::Catalog.find_by(hook: hook)).to be_nil
      expect(described_class.new(access: Shopify::Catalog::Access.new(account: account), source: 'synced')
                            .perform(query: 'Camisa')[:products]).to eq([])
    end

    it 'does not serve the local snapshot after scopes are revoked' do
      sync.perform
      hook.update!(settings: hook.settings.merge('scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',')))
      result = described_class.new(access: Shopify::Catalog::Access.new(account: account), source: 'synced').perform(query: 'Camisa')
      expect(result).to include(products: [], reconnect_required: true)
    end

    it 'makes an interrupted sync recoverable when eligibility is revoked' do
      catalog
      account.disable_features!('shopify_integration')
      sync.perform
      expect(catalog.reload).to have_attributes(sync_status: 'failed', error: 'catalog_ineligible')
      account.enable_features!('shopify_integration')
      expect { Shopify::Catalog::Synchronization.enqueue(access: Shopify::Catalog::Access.new(account: account)) }
        .to have_enqueued_job(Shopify::CatalogSyncJob)
    end

    %w[captain_integration shopify_integration].each do |feature|
      it "cancels its deferred run after losing #{feature} and permits a new run after restoration" do
        allow(client).to receive(:page).with(after: nil).and_return(products: [product], cursor: 'deferred', delay: 3)
        sync.perform
        old_run = catalog.reload.sync_run
        Account.find(account.id).disable_features!(feature)
        sync.perform(cursor: 'deferred')
        expect(catalog.reload).to have_attributes(sync_status: 'failed', error: 'catalog_ineligible')
        Account.find(account.id).enable_features!(feature)
        expect { Shopify::Catalog::Synchronization.enqueue(access: Shopify::Catalog::Access.new(account: account.reload)) }
          .to have_enqueued_job(Shopify::CatalogSyncJob)
        new_run = catalog.reload.sync_run
        expect(new_run).not_to eq(old_run)
        Shopify::Catalog::Synchronization.new(catalog: catalog, run: old_run).perform(cursor: 'deferred')
        expect(catalog.reload).to have_attributes(sync_run: new_run, sync_status: 'queued', error: nil)
      end
    end

    it 'filters incompatible variants before limiting matching local products' do
      sync.perform
      catalog.products.delete_all
      6.times do |index|
        variants = [product['variants'].first.merge('id' => 'red', 'title' => 'Rojo / L', 'sku' => 'CAM-R-L',
                                                    'options' => [{ 'name' => 'Color', 'value' => 'Rojo' }, { 'name' => 'Size', 'value' => 'L' }])]
        variants << product['variants'].first.merge('id' => 'blue', 'title' => 'Azul / S', 'sku' => 'CAM-A-S',
                                                    'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'S' }])
        if index == 5
          variants << product['variants'].first.merge('id' => 'wanted', 'title' => 'Azul / L', 'sku' => 'CAM-A-L',
                                                      'options' => [{ 'name' => 'Color', 'value' => 'Azul' }, { 'name' => 'Size', 'value' => 'L' }])
        end
        payload = product.merge('id' => "p#{index}", 'variants' => variants)
        catalog.products.create!(snapshot: catalog.snapshot, shopify_id: "p#{index}", payload: payload,
                                 search_text: Shopify::Catalog::ProductSerializer.search_text(payload))
      end
      result = described_class.new(access: access, source: 'synced').perform(query: 'Camisa Azul L')
      expect(result[:products].pluck('id')).to eq(['p5'])
      expect(result[:products].first['variants'].pluck('sku')).to eq(['CAM-A-L'])
      expect(result[:incomplete]).to be(false)
    end

    it 'reports the local candidate budget separately from known product truncation' do
      sync.perform
      catalog.products.delete_all
      rows = Array.new(101) do |index|
        { catalog_id: catalog.id, snapshot: catalog.snapshot, shopify_id: "p#{index}", payload: product.merge('id' => "p#{index}"),
          search_text: Shopify::Catalog::ProductSerializer.search_text(product), created_at: Time.current, updated_at: Time.current }
      end
      Shopify::CatalogProduct.create!(rows)
      result = described_class.new(access: access, source: 'synced').perform(query: 'Camisa')
      expect(result).to include(products_truncated: true, incomplete: true, incomplete_reason: 'candidate_budget')
      expect(result[:products].size).to eq(5)
    end

    it 'does not expose another account snapshot' do
      sync.perform
      other = create(:account)
      other.enable_features!('captain_integration', 'shopify_integration')
      create(:integrations_hook, :shopify, account: other, reference_id: 'other-store.myshopify.com', settings: {
               'scope' => Shopify::IntegrationHelper::OAUTH_SCOPES.join(','), 'installation_generation' => 'other-generation'
             })
      result = described_class.new(access: Shopify::Catalog::Access.new(account: other), source: 'synced').perform(query: 'Camisa')
      expect(result[:products]).to eq([])
    end

    it 'rejects an unrelated account hook on the model boundary' do
      other = create(:account)
      record = Shopify::Catalog.new(hook: hook, account: other, generation: 'g', shop_domain: hook.reference_id)
      expect(record).not_to be_valid
    end
  end
end
