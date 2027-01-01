require 'rails_helper'

RSpec.describe Captain::Eval::Budget do
  def record(budget, output_tokens)
    budget.record(model: 'gpt-6-luna', input_tokens: 0, cached_input_tokens: 0, output_tokens: output_tokens)
  end

  it 'defaults to the approved 5 USD limit and rejects a non-positive limit' do
    expect(described_class::DEFAULT_LIMIT_USD).to eq(5)
    expect { described_class.new(limit_usd: 0) }.to raise_error(ArgumentError)
  end

  it 'counts tokens and cost of every recorded attempt' do
    budget = described_class.new(limit_usd: 1)
    usage = budget.record(model: 'gpt-6-luna', input_tokens: 1_000, cached_input_tokens: 400, output_tokens: 200)
    expect(usage.cost_usd).to eq(budget.spent_usd)
    expect(budget.tokens).to eq(input_tokens: 1_000, cached_input_tokens: 400, cache_write_input_tokens: 0, output_tokens: 200)
  end

  it 'refuses the first attempt when even the initial estimate does not fit' do
    expect(described_class.new(limit_usd: '0.01')).not_to be_affordable
  end

  it 'stops before an attempt that would exceed the limit, using the most expensive attempt so far' do
    budget = described_class.new(limit_usd: '0.06')
    expect(budget).to be_affordable
    record(budget, 100_000) # 0.05
    expect(budget.spent_usd).to eq('0.05'.to_d)
    expect(budget).not_to be_affordable
    expect(budget.spent_usd).to be <= budget.limit_usd
  end

  it 'keeps going while attempts are cheap' do
    budget = described_class.new(limit_usd: '0.06')
    3.times { record(budget, 1_000) }
    expect(budget).to be_affordable
  end
end
