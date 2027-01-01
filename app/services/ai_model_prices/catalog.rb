# Official Standard prices (USD per million tokens, audio per minute) of the models the product uses
# or lets people choose. A nil cache_write means the provider publishes no separate write price,
# so writes are charged as normal input.
module AiModelPrices::Catalog
  Entry = Struct.new(:input, :cached_input, :cache_write, :output, :audio_per_minute, keyword_init: true)

  PRICES = {
    'gpt-6-luna' => Entry.new(input: '0.10', cached_input: '0.01', cache_write: '0.125', output: '0.50'),
    'gpt-6.1-sol' => Entry.new(input: '2.00', cached_input: '0.10', cache_write: '2.50', output: '10.00'),
    'gpt-6.2-sol' => Entry.new(input: '2.00', cached_input: '0.10', cache_write: '2.50', output: '10.00'),
    'gpt-6-sol' => Entry.new(input: '2.00', cached_input: '0.20', cache_write: '2.50', output: '10.00'),
    'gpt-6.1-terra' => Entry.new(input: '1.00', cached_input: '0.05', cache_write: '1.25', output: '5.00'),
    'gpt-6-astra' => Entry.new(input: '10.00', cached_input: '1.00', cache_write: '12.50', output: '50.00'),
    'gpt-5.4' => Entry.new(input: '2.50', cached_input: '0.25', output: '15.00'),
    'gpt-5.4-mini' => Entry.new(input: '0.75', cached_input: '0.075', output: '4.50'),
    'gpt-5.4-nano' => Entry.new(input: '0.20', cached_input: '0.02', output: '1.25'),
    'gpt-5-mini' => Entry.new(input: '0.25', cached_input: '0.025', output: '2.00'),
    'gpt-5-nano' => Entry.new(input: '0.05', cached_input: '0.005', output: '0.40'),
    'gpt-5.2' => Entry.new(input: '1.75', cached_input: '0.175', output: '14.00'),
    'gpt-5.1' => Entry.new(input: '1.25', cached_input: '0.125', output: '10.00'),
    'gpt-4.1' => Entry.new(input: '2.00', cached_input: '0.50', output: '8.00'),
    'gpt-4.1-mini' => Entry.new(input: '0.40', cached_input: '0.10', output: '1.60'),
    'gpt-4o' => Entry.new(input: '2.50', cached_input: '1.25', output: '10.00'),
    'gpt-4o-mini' => Entry.new(input: '0.15', cached_input: '0.075', output: '0.60'),
    'text-embedding-3-small' => Entry.new(input: '0.02', cached_input: '0', output: '0'),
    'text-embedding-3-large' => Entry.new(input: '0.13', cached_input: '0', output: '0'),
    'whisper-1' => Entry.new(input: '0', cached_input: '0', output: '0', audio_per_minute: '0.006'),
    'gpt-4o-transcribe' => Entry.new(input: '0', cached_input: '0', output: '0', audio_per_minute: '0.006'),
    'gpt-4o-mini-transcribe' => Entry.new(input: '0', cached_input: '0', output: '0', audio_per_minute: '0.003'),
    'gpt-transcribe' => Entry.new(input: '0', cached_input: '0', output: '0', audio_per_minute: '0.0045')
  }.freeze

  def self.for(model)
    PRICES[model.to_s]
  end

  def self.decimal(value)
    value.nil? ? nil : BigDecimal(value)
  end
end
