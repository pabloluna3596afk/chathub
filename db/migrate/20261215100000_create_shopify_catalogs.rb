class CreateShopifyCatalogs < ActiveRecord::Migration[7.2]
  def change
    create_table :shopify_catalogs do |t|
      t.references :hook, null: false, index: { unique: true }, foreign_key: { to_table: :integrations_hooks, on_delete: :cascade }
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :generation, null: false
      t.string :shop_domain, null: false
      t.string :sync_status, null: false, default: 'idle'
      t.string :sync_run
      t.string :snapshot
      t.string :error
      t.datetime :last_synced_at
      t.integer :product_count, null: false, default: 0
      t.timestamps
    end

    create_products
  end

  private

  def create_products
    create_table :shopify_catalog_products do |t|
      t.references :catalog, null: false, foreign_key: { to_table: :shopify_catalogs, on_delete: :cascade }
      t.string :snapshot, null: false
      t.string :shopify_id, null: false
      t.jsonb :payload, null: false, default: {}
      t.text :search_text, null: false
      t.timestamps
    end
    add_index :shopify_catalog_products, [:catalog_id, :snapshot, :shopify_id], unique: true, name: 'index_shopify_catalog_products_identity'
    add_index :shopify_catalog_products, :search_text, using: :gin, opclass: :gin_trgm_ops
  end
end
