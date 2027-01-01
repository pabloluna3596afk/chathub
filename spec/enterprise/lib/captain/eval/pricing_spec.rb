require 'rails_helper'

RSpec.describe Captain::Eval::Pricing do
  subject(:pricing) { described_class.new }

  it 'charges what is written to the cache at its own price' do
    cost = described_class.new.cost(model: 'gpt-6-luna', input_tokens: 4_892_680, cached_input_tokens: 3_171_252,
                                    cache_write_input_tokens: 1_718_566, output_tokens: 50_546)

    expect(cost).to be_within(0.001).of(0.272)
  end

  def cost(input: 0, cached: 0, output: 0, model: 'gpt-6-luna')
    pricing.cost(model: model, input_tokens: input, cached_input_tokens: cached, output_tokens: output)
  end

  it 'charges gpt-6-luna per million tokens from the single price file' do
    expect(cost(input: 1_000_000)).to eq('0.10'.to_d)
    expect(cost(input: 1_000_000, cached: 1_000_000)).to eq('0.01'.to_d)
    expect(cost(output: 1_000_000)).to eq('0.50'.to_d)
  end

  it 'charges only the uncached part of the input at the full input price' do
    expect(cost(input: 1_800, cached: 1_200, output: 60)).to eq(((600 * '0.10'.to_d) + (1_200 * '0.01'.to_d) + (60 * '0.50'.to_d)) / 1_000_000)
  end

  it 'matches the product cost calculation' do
    AiModelPrice.create!(model: 'gpt-6-luna', effective_from: 1.year.ago, input_per_million: '0.10', cached_input_per_million: '0.01',
                         output_per_million: '0.50', active: true)
    expected = AiUsageEvent.calculate_cost(model: 'gpt-6-luna', input_tokens: 5_000, cached_input_tokens: 4_000, output_tokens: 700)
    expect(cost(input: 5_000, cached: 4_000, output: 700)).to eq(expected)
  end

  it 'never estimates an unknown model as free' do
    expect { cost(input: 1, model: 'modelo-inventado') }.to raise_error(described_class::UnknownModel, /modelo-inventado/)
  end
end
