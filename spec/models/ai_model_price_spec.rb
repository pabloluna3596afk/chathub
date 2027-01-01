require 'rails_helper'

RSpec.describe AiModelPrice do
  it 'seeds the gpt-6-luna rates for standard input, cached input, and output' do
    described_class.seed_defaults!

    price = described_class.find_by!(model: 'gpt-6-luna')
    expect(price).to have_attributes(
      input_per_million: BigDecimal('0.10'),
      cached_input_per_million: BigDecimal('0.01'),
      output_per_million: BigDecimal('0.50'),
      cache_write_input_per_million: BigDecimal('0.125')
    )
  end

  it 'seeds official prices for every priced model in the product catalog and leaves the rest at zero' do
    described_class.seed_defaults!

    expect(described_class.find_by!(model: 'gpt-6.1-sol')).to have_attributes(
      input_per_million: BigDecimal(2), cached_input_per_million: BigDecimal('0.1'),
      cache_write_input_per_million: BigDecimal('2.5'), output_per_million: BigDecimal(10), active: true
    )
    expect(described_class.find_by!(model: 'gpt-5.1')).to have_attributes(
      input_per_million: BigDecimal('1.25'), cache_write_input_per_million: nil
    )
    expect(described_class.find_by!(model: 'gpt-transcribe').audio_per_minute).to eq(BigDecimal('0.0045'))
    expect(described_class.find_by!(model: 'claude-haiku-4.5')).to have_attributes(
      input_per_million: 0, output_per_million: 0, active: false
    )
  end

  describe '#cache_write_price' do
    it 'falls back to the normal input price when no write price is set' do
      price = described_class.new(input_per_million: 1.25)
      expect(price.cache_write_price).to eq(BigDecimal('1.25'))
      price.cache_write_input_per_million = 1.5
      expect(price.cache_write_price).to eq(BigDecimal('1.5'))
    end
  end

  it 'rejects a negative cache write price' do
    price = described_class.new(model: 'x', effective_from: Time.current, cache_write_input_per_million: -1)
    expect(price).not_to be_valid
  end
end
