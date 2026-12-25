# What ChatHub would propose for a vector, using ONLY the examples already learned in the same account. The caller
# passes the row being learned so it can never vote for itself; its labels are not even written yet at this point.
class LabelLearning::Predictor
  Result = Struct.new(:label_id, :confidence)

  def initialize(account_id:, valid_label_ids:)
    @account_id = account_id
    @valid_label_ids = valid_label_ids
  end

  def call(vector, exclude_id: nil)
    rules = LabelLearning::Rules
    neighbours = nearest(vector, exclude_id)
    return if neighbours.size < rules::MIN_EXAMPLES_TO_PREDICT

    scores, total = weigh(neighbours)
    label_id, best = scores.max_by { |_, score| score }
    return if label_id.nil? || total <= 0

    confidence = best / total
    Result.new(label_id, confidence) if confidence >= rules::MIN_CONFIDENCE
  end

  private

  def weigh(neighbours)
    scores = Hash.new(0.0)
    total = 0.0
    neighbours.each do |example|
      weight = 1.0 - example.neighbor_distance.to_f
      total += weight
      (example.label_ids & @valid_label_ids).each { |label_id| scores[label_id] += weight }
    end
    [scores, total]
  end

  def nearest(vector, exclude_id)
    scope = LabelLearning::Example.usable.where(account_id: @account_id)
    scope = scope.where.not(id: exclude_id) if exclude_id
    scope.nearest_neighbors(:embedding, vector, distance: 'cosine').first(LabelLearning::Rules::NEIGHBOURS)
  end
end
