# One row per conversation ChatHub looked at to propose a label: what it proposed (if anything), when it last looked and
# whether the team dismissed it. The row is also what keeps ChatHub from proposing the same chat twice and what tells the
# learning that a proposal may have influenced the team (so that chat is not counted in the hit rate).
# Rows go away with their conversation or account (foreign keys). No text is stored.
class CreateLabelLearningSuggestions < ActiveRecord::Migration[8.0]
  def change
    create_table :label_learning_suggestions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :conversation, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.integer :label_id
      t.float :confidence
      t.integer :status, null: false, default: 0
      t.integer :incoming_count, null: false, default: 0
      t.datetime :calculated_at, null: false
      t.timestamps
    end

    add_index :label_learning_suggestions, [:account_id, :calculated_at], name: 'idx_label_suggestions_on_account_and_calculated_at'
  end
end
