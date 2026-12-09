class AddShopifyOfflineCredentials < ActiveRecord::Migration[7.2]
  def change
    add_column :integrations_hooks, :shopify_refresh_token, :text
    add_column :integrations_hooks, :shopify_token_metadata, :text
    add_index :integrations_hooks, :account_id, unique: true,
                                                where: "app_id = 'shopify'", name: 'index_shopify_hooks_unique_account'
    add_index :integrations_hooks, 'lower(reference_id)', unique: true,
                                                          where: "app_id = 'shopify'", name: 'index_shopify_hooks_unique_shop'
  end
end
