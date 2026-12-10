class CreateShopifyInstallationIntents < ActiveRecord::Migration[7.2]
  def change
    create_table :shopify_installation_intents do |t|
      t.string :nonce_digest, null: false
      t.string :shop, null: false
      t.text :credentials
      t.references :account, foreign_key: true
      t.references :user, foreign_key: true
      t.bigint :account_generation
      t.bigint :shop_generation, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.timestamps
    end
    add_index :shopify_installation_intents, :nonce_digest, unique: true
    add_index :shopify_installation_intents, :shop
    add_index :shopify_installation_intents, :expires_at
  end
end
