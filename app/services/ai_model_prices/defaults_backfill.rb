# Completes AiModelPrice for installed accounts without touching prices a person already set:
#  - rows with a cache-write price left empty get one (only when the catalog has a separate write price);
#  - rows of a known model whose prices are ALL zero get the official price and become active;
#  - models that already logged usage but have no price row get one dated like the default seed.
class AiModelPrices::DefaultsBackfill
  DEFAULT_EFFECTIVE_FROM = '2026-01-01'.freeze

  def perform
    AiModelPrice.reset_column_information
    AiModelPrice.find_each { |price| complete(price) }
    create_missing_rows
  end

  private

  def complete(price)
    entry = AiModelPrices::Catalog.for(price.model)
    return unless entry

    if all_zero?(price)
      price.update!(official_attributes(entry).merge(active: true))
    elsif price.cache_write_input_per_million.nil? && entry.cache_write && price.input_per_million.positive?
      price.update!(cache_write_input_per_million: scaled_write_price(price, entry))
    end
  end

  def all_zero?(price)
    price.input_per_million.zero? && price.cached_input_per_million.zero? &&
      price.output_per_million.zero? && price.audio_per_minute.to_d.zero?
  end

  # Keeps the official write/input ratio when the input price was edited by hand.
  def scaled_write_price(price, entry)
    ratio = AiModelPrices::Catalog.decimal(entry.cache_write) / AiModelPrices::Catalog.decimal(entry.input)
    (price.input_per_million * ratio).round(8)
  end

  def official_attributes(entry)
    {
      input_per_million: AiModelPrices::Catalog.decimal(entry.input),
      cached_input_per_million: AiModelPrices::Catalog.decimal(entry.cached_input),
      output_per_million: AiModelPrices::Catalog.decimal(entry.output),
      cache_write_input_per_million: AiModelPrices::Catalog.decimal(entry.cache_write),
      audio_per_minute: AiModelPrices::Catalog.decimal(entry.audio_per_minute)
    }
  end

  def create_missing_rows
    priced = AiModelPrice.distinct.pluck(:model)
    used = AiUsageEvent.where(model: AiModelPrices::Catalog::PRICES.keys).distinct.pluck(:model)
    (used - priced).each do |model|
      AiModelPrice.create!(
        official_attributes(AiModelPrices::Catalog.for(model)).merge(
          model: model, effective_from: Time.zone.parse(DEFAULT_EFFECTIVE_FROM), active: true
        )
      )
    end
  end
end
