# Silent label learning: one meaning vector per labelled conversation, the labels the team chose, and the guess made
# before seeing them. Rows go away with their conversation or account (foreign keys), so nothing needs a model hook.
# No vector index on purpose: the search is always inside one account (thousands of rows at most), where an exact scan
# over the account index is faster to maintain and never misses neighbours the way an approximate index with a filter can.
class CreateLabelLearningExamples < ActiveRecord::Migration[8.0]
  def change
    create_table :label_learning_examples do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :conversation, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.vector :embedding, limit: 256, null: false
      t.integer :label_ids, array: true, null: false, default: []
      t.integer :predicted_label_id
      t.float :predicted_confidence
      t.boolean :prediction_hit # rubocop:disable Rails/ThreeStateBooleanColumn -- NULL means "no verdict" (no proposal, or no labels now)
      t.datetime :learned_at
      t.timestamps
    end

    add_index :label_learning_examples, [:account_id, :learned_at], name: 'idx_label_learning_on_account_and_learned_at'
    add_index :label_learning_examples, [:account_id, :predicted_label_id, :learned_at],
              where: 'predicted_label_id IS NOT NULL AND prediction_hit IS NOT NULL',
              name: 'idx_label_learning_scored_attempts'
  end
end
