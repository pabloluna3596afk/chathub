class CreateOpportunityLostReasons < ActiveRecord::Migration[7.2]
  def change
    create_table :opportunity_lost_reasons do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, limit: 60
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :opportunity_lost_reasons, 'account_id, lower(name)', unique: true, name: 'index_opportunity_lost_reasons_on_account_and_name'
  end
end
