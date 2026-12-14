module Enterprise::Captain::ShopifyCatalogRefreshJob
  def perform
    assistants = Captain::Assistant.customer_visible.where('config @> ?', { shopify_catalog: { enabled: true, source: 'synced' } }.to_json)
    Account.where(id: assistants.select(:account_id)).find_each do |account|
      Shopify::Catalog::Synchronization.enqueue(access: Shopify::Catalog::Access.new(account: account))
    end
  end
end
