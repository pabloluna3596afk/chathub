class CreateOpportunityStageChanges < ActiveRecord::Migration[7.2]
  def change
    create_table :opportunity_stage_changes do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :opportunity, null: false, foreign_key: { on_delete: :cascade }
      t.references :from_stage, foreign_key: { to_table: :pipeline_stages, on_delete: :nullify }
      t.references :to_stage, foreign_key: { to_table: :pipeline_stages, on_delete: :nullify }
      t.string :from_stage_name
      t.string :to_stage_name, null: false
      t.string :actor_type, null: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.bigint :automation_rule_id
      t.string :reason, null: false
      t.integer :seconds_in_previous_stage
      t.jsonb :metadata, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :opportunity_stage_changes, [:opportunity_id, :created_at]
    add_index :opportunity_stage_changes, [:account_id, :to_stage_id, :created_at]
  end
end
