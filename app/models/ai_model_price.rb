class AiModelPrice < ApplicationRecord
  validates :model, :effective_from, presence: true
  validates :model, uniqueness: { scope: :effective_from }
  validates :input_per_million, :cached_input_per_million, :output_per_million,
            numericality: { greater_than_or_equal_to: 0 }
  validates :audio_per_minute, :cache_write_input_per_million,
            numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  scope :active, -> { where(active: true) }

  def self.current_for(model, at: Time.current)
    active.where(model: model).where('effective_from <= ?', at).order(effective_from: :desc).first
  end

  # Price of tokens written to the provider's cache. Providers that publish no separate price charge them as normal input.
  def cache_write_price
    cache_write_input_per_million || input_per_million
  end

  def self.seed_defaults!
    models = YAML.load_file(Rails.root.join('config/llm.yml')).fetch('models').keys
    models.each do |model|
      entry = AiModelPrices::Catalog.for(model)
      find_or_create_by!(model: model, effective_from: Time.zone.parse('2026-01-01')) do |price|
        price.assign_attributes(default_attributes(entry))
        price.active = entry.present?
      end
    end
  end

  def self.default_attributes(entry)
    return { input_per_million: 0, cached_input_per_million: 0, output_per_million: 0 } unless entry

    {
      input_per_million: entry.input, cached_input_per_million: entry.cached_input,
      output_per_million: entry.output, cache_write_input_per_million: entry.cache_write,
      audio_per_minute: entry.audio_per_minute
    }
  end
end
