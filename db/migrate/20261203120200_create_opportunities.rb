class CreateOpportunities < ActiveRecord::Migration[7.2]
  TERMINAL_KIND_PREDICATE = "((kind)::text = ANY ((ARRAY['won'::character varying, 'lost'::character varying])::text[]))".freeze

  def up
    create_opportunities_table
    add_opportunity_indexes
    add_terminal_stage_index
  end

  def create_opportunities_table
    create_table :opportunities do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :contact, null: false, foreign_key: { on_delete: :cascade }
      t.references :pipeline_stage, null: false, foreign_key: true
      t.references :assignee, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :conversation, foreign_key: { on_delete: :nullify }
      t.bigint :inbox_id
      t.string :status, null: false, default: 'open'
      t.string :source, null: false, default: 'manual'
      t.jsonb :source_details, null: false, default: {}
      t.decimal :amount, precision: 12, scale: 2
      t.string :currency, null: false, default: 'USD'
      t.references :lost_reason, foreign_key: { to_table: :opportunity_lost_reasons, on_delete: :nullify }
      t.string :lost_note, limit: 280
      t.datetime :stage_entered_at, null: false
      t.datetime :closed_at
      t.timestamps
    end
  end

  def add_opportunity_indexes
    add_index :opportunities, [:account_id, :contact_id], unique: true, where: "status = 'open'",
                                                          name: 'index_opportunities_one_open_per_contact'
    add_index :opportunities, [:account_id, :status, :pipeline_stage_id]
    add_index :opportunities, [:account_id, :assignee_id, :status]
    add_index :opportunities, :closed_at
  end

  def down
    remove_index :pipeline_stages, name: 'index_pipeline_stages_unique_terminal_kind'
    drop_table :opportunities
  end

  def add_terminal_stage_index
    add_index :pipeline_stages, [:account_id, :kind],
              unique: true,
              where: TERMINAL_KIND_PREDICATE,
              name: 'index_pipeline_stages_unique_terminal_kind'
  end
end
