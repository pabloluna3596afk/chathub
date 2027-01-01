class AiUsageEvent < ApplicationRecord
  BUCKETS = %w[captain_responses copilot internal unmapped].freeze

  belongs_to :account

  validates :bucket, inclusion: { in: BUCKETS }
  validates :feature, :model, :provider, :usage_group_id, :created_at, presence: true
  validates :status, inclusion: { in: %w[ok error] }
  validates :units, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :input_tokens, :cached_input_tokens, :cache_write_input_tokens, :output_tokens, :reasoning_tokens,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :audio_duration_seconds, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  scope :for_month, ->(date) { where(created_at: date.all_month) }

  # input_tokens is the total input. Cache reads and cache writes are parts of it, so the
  # normally priced input is the total minus both.
  # rubocop:disable Metrics/ParameterLists
  def self.calculate_cost(model:, input_tokens:, cached_input_tokens:, output_tokens:, cache_write_input_tokens: 0,
                          at: Time.current)
    price = AiModelPrice.current_for(model, at: at)
    return 0.to_d unless price

    total_input = input_tokens.to_i
    read_tokens = [cached_input_tokens.to_i, total_input].min
    write_tokens = [cache_write_input_tokens.to_i, total_input - read_tokens].min
    normal_input = [total_input - read_tokens - write_tokens, 0].max
    ((normal_input * price.input_per_million) +
      (read_tokens * price.cached_input_per_million) +
      ([write_tokens, 0].max * price.cache_write_price) +
      (output_tokens.to_i * price.output_per_million)) / 1_000_000
  end
  # rubocop:enable Metrics/ParameterLists

  def self.calculate_audio_cost(model:, duration_seconds:, at: Time.current)
    return 0.to_d if duration_seconds.nil?

    price = AiModelPrice.current_for(model, at: at)
    return 0.to_d unless price&.audio_per_minute

    BigDecimal(duration_seconds.to_s) * price.audio_per_minute / 60
  end
end
