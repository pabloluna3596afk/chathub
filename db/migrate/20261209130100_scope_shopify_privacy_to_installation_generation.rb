class ScopeShopifyPrivacyToInstallationGeneration < ActiveRecord::Migration[7.2]
  def change
    remove_index :shopify_notice_consents, [:hook_id, :customer_key]
    add_index :shopify_notice_consents, [:hook_id, :generation, :customer_key], unique: true, name: 'index_shopify_consent_generation'
    add_column :shopify_privacy_exports, :generation, :string
    change_column_null :shopify_privacy_exports, :generation, false
    add_index :shopify_privacy_exports, [:hook_id, :generation, :customer_key], name: 'index_shopify_export_generation'
  end
end
