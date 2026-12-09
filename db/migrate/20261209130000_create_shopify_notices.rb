class CreateShopifyNotices < ActiveRecord::Migration[7.2]
  def change
    create_settings
    create_consents
    create_deliveries
    create_exports
  end

  private

  def create_settings
    create_table :shopify_notice_settings do |t|
      t.references :hook, null: false, foreign_key: { to_table: :integrations_hooks }, index: { unique: true }
      t.references :inbox, foreign_key: { on_delete: :nullify }
      t.boolean :enabled, null: false, default: false
      t.jsonb :events, null: false, default: {}
      t.timestamps
    end
  end

  def create_consents
    create_table :shopify_notice_consents do |t|
      t.references :hook, null: false, foreign_key: { to_table: :integrations_hooks }
      t.references :contact, foreign_key: { on_delete: :nullify }
      t.string :customer_key, null: false
      t.string :generation, null: false
      t.boolean :granted, null: false, default: false
      t.boolean :redacted, null: false, default: false
      t.text :evidence
      t.timestamps
    end
    add_index :shopify_notice_consents, [:hook_id, :customer_key], unique: true
  end

  def create_deliveries
    create_table :shopify_notice_deliveries do |t|
      t.references :hook, null: false, foreign_key: { to_table: :integrations_hooks }
      t.references :message, foreign_key: { on_delete: :nullify }
      t.string :generation, null: false
      t.string :event_key, null: false
      t.string :business_key, null: false
      t.string :customer_key, null: false
      t.string :event, null: false
      t.string :status, null: false, default: 'queued'
      t.string :reason
      t.text :data
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :shopify_notice_deliveries, [:hook_id, :generation, :event_key], unique: true, name: 'index_shopify_notice_event'
    add_index :shopify_notice_deliveries, [:hook_id, :generation, :business_key], unique: true, name: 'index_shopify_notice_business'
  end

  def create_exports
    create_table :shopify_privacy_exports do |t|
      t.references :hook, null: false, foreign_key: { to_table: :integrations_hooks }
      t.string :customer_key, null: false
      t.text :data, null: false
      t.datetime :expires_at, null: false
      t.timestamps
    end
  end
end
