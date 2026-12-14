class Shopify::CatalogProduct < ApplicationRecord
  self.table_name = 'shopify_catalog_products'

  belongs_to :catalog, class_name: 'Shopify::Catalog'
  validates :snapshot, :shopify_id, :search_text, presence: true
  validates :shopify_id, uniqueness: { scope: [:catalog_id, :snapshot] }

  scope :matching, lambda { |query|
    query.split.reduce(all) { |scope, term| scope.where('search_text ILIKE ?', "%#{sanitize_sql_like(term)}%") }
  }
end
