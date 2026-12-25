# Read side of the silent learning: how well ChatHub would label this account's chats, overall and label by label.
# No endpoint or screen uses it yet. Everything is read from the account's own rows.
#
#   LabelLearning::StatsService.new(account).call
#   # => { overall_accuracy: 0.84, overall_attempts: 63, learned_conversations: 410,
#   #      labels: [{ label_id: 3, title: 'cita', examples: 52, attempts: 30, hits: 27, accuracy: 0.9, status: :ready }, ...] }
#
# Statuses: :ready (>= READY_ACCURACY over >= MIN_ATTEMPTS recent attempts), :studying, :few_examples.
# Accuracy is nil until the label has an attempt. Only the last WINDOW attempts of each label are counted.
class LabelLearning::StatsService
  def initialize(account)
    @account = account
  end

  def call
    labels = @account.labels.reorder(:title).pluck(:id, :title)
    examples = example_counts
    attempts = attempt_counts
    rows = labels.map { |id, title| row(id, title, examples[id].to_i, attempts[id]) }
    total = rows.sum { |r| r[:attempts] }
    hits = rows.sum { |r| r[:hits] }
    {
      overall_accuracy: total.zero? ? nil : (hits.to_f / total).round(4),
      overall_attempts: total,
      learned_conversations: LabelLearning::Example.where(account_id: @account.id).learned.count,
      labels: rows
    }
  end

  private

  def row(id, title, examples, attempt)
    attempts = attempt ? attempt[:attempts] : 0
    hits = attempt ? attempt[:hits] : 0
    accuracy = attempts.zero? ? nil : (hits.to_f / attempts).round(4)
    { label_id: id, title: title, examples: examples, attempts: attempts, hits: hits, accuracy: accuracy,
      status: status(examples, attempts, accuracy) }
  end

  def status(examples, attempts, accuracy)
    rules = LabelLearning::Rules
    return :few_examples if examples < rules::MIN_EXAMPLES_PER_LABEL
    return :ready if attempts >= rules::MIN_ATTEMPTS && accuracy >= rules::READY_ACCURACY

    :studying
  end

  def example_counts
    sql = 'SELECT label_id, COUNT(*) FROM label_learning_examples, unnest(label_ids) AS label_id ' \
          'WHERE account_id = ? AND learned_at IS NOT NULL GROUP BY label_id'
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array([sql, @account.id]))
    rows.to_h { |label_id, count| [label_id.to_i, count.to_i] }
  end

  def attempt_counts
    sql = <<~SQL.squish
      SELECT predicted_label_id, COUNT(*), COUNT(*) FILTER (WHERE prediction_hit)
      FROM (
        SELECT predicted_label_id, prediction_hit,
               ROW_NUMBER() OVER (PARTITION BY predicted_label_id ORDER BY learned_at DESC, id DESC) AS position
        FROM label_learning_examples
        WHERE account_id = ? AND predicted_label_id IS NOT NULL AND prediction_hit IS NOT NULL
      ) recent
      WHERE position <= ?
      GROUP BY predicted_label_id
    SQL
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array([sql, @account.id, LabelLearning::Rules::WINDOW]))
    rows.to_h { |label_id, count, hits| [label_id.to_i, { attempts: count.to_i, hits: hits.to_i }] }
  end
end
