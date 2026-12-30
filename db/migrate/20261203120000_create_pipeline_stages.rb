class CreatePipelineStages < ActiveRecord::Migration[7.2]
  def change
    create_table :pipeline_stages do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, limit: 40
      t.integer :position, null: false, default: 0
      t.string :kind, null: false, default: 'open'
      t.string :color, null: false, default: 'slate'
      t.integer :stale_after_days
      t.string :system_key
      t.timestamps
    end
    add_index :pipeline_stages, [:account_id, :position]
    add_index :pipeline_stages, [:account_id, :system_key], unique: true, where: 'system_key IS NOT NULL'
    add_index :pipeline_stages, 'account_id, lower(name)', unique: true, name: 'index_pipeline_stages_on_account_and_name'
  end
end
