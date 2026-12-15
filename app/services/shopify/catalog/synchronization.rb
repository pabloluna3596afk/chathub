class Shopify::Catalog::Synchronization
  def self.enqueue(access:)
    return unless access.eligible?

    hook = access.hook
    hook.with_lock do
      return unless access.eligible?

      catalog = prepare(hook)
      return catalog if %w[queued syncing].include?(catalog.sync_status)

      catalog.products.where.not(snapshot: catalog.snapshot).delete_all if catalog.persisted?
      catalog.update!(sync_status: 'queued', sync_run: SecureRandom.uuid, error: nil)
      Shopify::CatalogSyncJob.perform_later(catalog.id, catalog.sync_run)
      catalog
    end
  end

  def self.prepare(hook)
    catalog = Shopify::Catalog.find_or_initialize_by(hook: hook)
    return catalog if catalog.persisted? && catalog.current_installation?(hook)

    catalog.products.delete_all if catalog.persisted?
    catalog.assign_attributes(account: hook.account, generation: hook.settings.fetch('installation_generation'),
                              shop_domain: hook.reference_id, snapshot: nil, last_synced_at: nil, product_count: 0, sync_status: 'idle')
    catalog
  end
  private_class_method :prepare

  def initialize(catalog:, run:)
    @catalog = catalog
    @run = run
  end

  def perform(cursor: nil)
    @catalog.hook.with_lock do
      @catalog.reload
      return unless continue_sync?

      @catalog.update!(sync_status: 'syncing')
    end
    page = Shopify::Catalog::Client.new(hook: @catalog.hook).page(after: cursor)
    apply_page(page)
  rescue Shopify::Catalog::Client::Error
    @catalog.with_lock do
      @catalog.update!(sync_status: 'failed', error: 'catalog_unavailable') if @catalog.sync_run == @run
    end
  rescue ActiveRecord::RecordNotFound
    nil
  end

  private

  def apply_page(page)
    @catalog.hook.with_lock do
      @catalog.reload
      return unless continue_sync?

      store(page.fetch(:products))
      if page[:cursor]
        Shopify::CatalogSyncJob.set(wait: page.fetch(:delay).seconds).perform_later(@catalog.id, @run, page[:cursor])
      else
        publish!
      end
    end
  end

  def continue_sync?
    return false unless @catalog.sync_run == @run && %w[queued syncing].include?(@catalog.sync_status)

    access = Shopify::Catalog::Access.new(account: @catalog.account)
    return true if @catalog.current_installation?(@catalog.hook.reload) && access.eligible?

    @catalog.update!(sync_status: 'failed', error: 'catalog_ineligible')
    false
  end

  def store(products)
    products.each do |product|
      row = @catalog.products.find_or_initialize_by(snapshot: @run, shopify_id: product.fetch('id'))
      variants = (row.payload.fetch('variants', []) + product.fetch('variants')).uniq { |variant| variant.fetch('id') }
      payload = product.merge('variants' => variants)
      row.update!(payload: payload, search_text: Shopify::Catalog::ProductSerializer.search_text(payload))
    end
  end

  def publish!
    @catalog.update!(snapshot: @run, last_synced_at: Time.current, sync_status: 'completed', error: nil,
                     product_count: @catalog.products.where(snapshot: @run).count)
    @catalog.products.where.not(snapshot: @run).delete_all
  end
end
