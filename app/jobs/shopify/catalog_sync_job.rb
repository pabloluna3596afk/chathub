class Shopify::CatalogSyncJob < ApplicationJob
  queue_as :low
  discard_on ActiveRecord::RecordNotFound

  def perform(catalog_id, run, cursor = nil)
    catalog = Shopify::Catalog.find_by(id: catalog_id)
    return unless catalog

    Shopify::Catalog::Synchronization.new(catalog: catalog, run: run).perform(cursor: cursor)
  end
end
