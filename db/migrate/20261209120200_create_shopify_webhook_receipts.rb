class CreateShopifyWebhookReceipts < ActiveRecord::Migration[7.2]
  def change
    create_table :shopify_webhook_receipts do |t|
      t.string :shop, null: false
      t.string :event_id, null: false
      t.string :topic, null: false
      t.references :hook, foreign_key: { to_table: :integrations_hooks, on_delete: :nullify }
      t.string :installation_generation
      t.datetime :occurred_at, null: false
      t.text :payload
      t.datetime :processed_at
      t.string :outcome
      t.timestamps
    end
    add_index :shopify_webhook_receipts, [:shop, :event_id, :topic], unique: true, name: 'index_shopify_webhook_receipts_identity'
    add_index :shopify_webhook_receipts, :created_at
  end
end
