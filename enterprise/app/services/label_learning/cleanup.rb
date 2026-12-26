# A deleted label leaves its id inside old examples. Reads and predictions already ignore ids that no longer exist; this
# removes them from the rows, at most once a day per account, so the table does not keep dead references.
# Renaming needs nothing: examples hold label ids, not titles.
module LabelLearning::Cleanup
  module_function

  def call(account_id, valid_label_ids)
    return if valid_label_ids.empty?
    return unless Redis::Alfred.set(key(account_id), '1', nx: true, ex: 1.day.to_i)

    sql = ActiveRecord::Base.sanitize_sql_array([<<~SQL.squish, { valid: valid_label_ids, account_id: account_id }])
      UPDATE label_learning_examples
      SET label_ids = ARRAY(SELECT id FROM unnest(label_ids) AS id WHERE id = ANY(ARRAY[:valid]::integer[])),
          predicted_label_id = CASE WHEN predicted_label_id = ANY(ARRAY[:valid]::integer[]) THEN predicted_label_id END,
          predicted_confidence = CASE WHEN predicted_label_id = ANY(ARRAY[:valid]::integer[]) THEN predicted_confidence END,
          prediction_hit = CASE WHEN predicted_label_id = ANY(ARRAY[:valid]::integer[]) THEN prediction_hit END
      WHERE account_id = :account_id
        AND (NOT (label_ids <@ ARRAY[:valid]::integer[])
             OR (predicted_label_id IS NOT NULL AND NOT (predicted_label_id = ANY(ARRAY[:valid]::integer[]))))
    SQL
    ActiveRecord::Base.connection.execute(sql)
  end

  def key(account_id)
    "label_learning:cleanup:#{account_id}"
  end
end
