require 'rails_helper'

RSpec.describe AiModelPrices::DefaultsBackfill do
  let(:effective_from) { Time.zone.parse('2026-01-01') }

  def create_price(model, input, cached, output, **extra)
    AiModelPrice.create!(model: model, input_per_million: input, cached_input_per_million: cached,
                         output_per_million: output, effective_from: effective_from, **extra)
  end

  it 'completes the write price of existing rows without changing prices a person already set' do
    luna = create_price('gpt-6-luna', 0.10, 0.01, 0.50)
    custom = create_price('gpt-6.1-terra', 1.5, 0.1, 6)
    no_write_rate = create_price('gpt-5.1', 3, 0.3, 12)

    described_class.new.perform

    expect(luna.reload).to have_attributes(input_per_million: BigDecimal('0.1'), cache_write_input_per_million: BigDecimal('0.125'))
    expect(custom.reload).to have_attributes(
      input_per_million: BigDecimal('1.5'), output_per_million: BigDecimal(6),
      cache_write_input_per_million: BigDecimal('1.875')
    )
    expect(no_write_rate.reload).to have_attributes(input_per_million: BigDecimal(3), cache_write_input_per_million: nil)
  end

  it 'keeps a write price a person already set' do
    price = create_price('gpt-6-luna', 0.10, 0.01, 0.50, cache_write_input_per_million: 0.2)

    described_class.new.perform

    expect(price.reload.cache_write_input_per_million).to eq(BigDecimal('0.2'))
  end

  it 'prices and activates rows of known models that are all zeros, and ignores unknown models' do
    sol = create_price('gpt-6.1-sol', 0, 0, 0, active: false)
    transcribe = create_price('gpt-transcribe', 0, 0, 0, active: false)
    unknown = create_price('claude-haiku-4.5', 0, 0, 0, active: false)

    described_class.new.perform

    expect(sol.reload).to have_attributes(
      input_per_million: BigDecimal(2), cached_input_per_million: BigDecimal('0.1'),
      cache_write_input_per_million: BigDecimal('2.5'), output_per_million: BigDecimal(10), active: true
    )
    expect(transcribe.reload).to have_attributes(audio_per_minute: BigDecimal('0.0045'), active: true)
    expect(unknown.reload).to have_attributes(input_per_million: 0, active: false)
  end

  it 'creates a row for a known model that logged usage but has no price' do
    account = create(:account)
    AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'x', model: 'gpt-6-astra', provider: 'openai',
                         usage_group_id: SecureRandom.uuid, created_at: Time.current)

    expect { described_class.new.perform }.to change(AiModelPrice, :count).by(1)

    expect(AiModelPrice.find_by!(model: 'gpt-6-astra')).to have_attributes(
      input_per_million: BigDecimal(10), cache_write_input_per_million: BigDecimal('12.5'), effective_from: effective_from
    )
  end

  it 'is safe to run twice and works with no rows' do
    expect { described_class.new.perform }.not_to change(AiModelPrice, :count)
    create_price('gpt-6-luna', 0.10, 0.01, 0.50)
    described_class.new.perform
    expect { described_class.new.perform }.not_to(change { AiModelPrice.pluck(:cache_write_input_per_million) })
  end
end
