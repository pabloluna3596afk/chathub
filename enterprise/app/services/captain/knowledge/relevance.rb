# Keeps only the knowledge results close enough to the question.
class Captain::Knowledge::Relevance
  CONFIG_NAME = 'CAPTAIN_FAQ_MAX_DISTANCE'.freeze
  DEFAULT_MAX_DISTANCE = 0.55
  RANGE = (0.20..1.00)

  # Results a little farther than the filter allows: offered as «maybe related» when nothing passes it.
  NEAR_CONFIG_NAME = 'CAPTAIN_FAQ_NEAR_DISTANCE'.freeze
  DEFAULT_NEAR_DISTANCE = 0.70
  NEAR_LIMIT = 2

  Result = Data.define(:kept, :best_distance, :threshold, :filtered)

  def self.max_distance
    value = Float(InstallationConfig.find_by(name: CONFIG_NAME)&.value.to_s, exception: false)
    (value || DEFAULT_MAX_DISTANCE).clamp(RANGE.min, RANGE.max)
  end

  def self.near_distance
    value = Float(InstallationConfig.find_by(name: NEAR_CONFIG_NAME)&.value.to_s, exception: false)
    (value || DEFAULT_NEAR_DISTANCE).clamp(max_distance, RANGE.max)
  end

  # The closest results beyond the filter and within the near limit (never the ones already kept).
  def self.near(responses, kept)
    limit = near_distance
    (responses - kept).select { |response| response.try(:neighbor_distance)&.<=(limit) }
                      .sort_by(&:neighbor_distance).first(NEAR_LIMIT)
  end

  def self.apply(responses)
    threshold = max_distance
    distances = responses.filter_map { |response| response.try(:neighbor_distance) }
    kept = responses.select { |response| within?(response, threshold) }
    Result.new(kept: kept, best_distance: distances.min, threshold: threshold, filtered: true)
  end

  def self.within?(response, threshold)
    distance = response.try(:neighbor_distance)
    distance.nil? || distance <= threshold
  end
end
