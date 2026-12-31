require 'yaml'

# Tarifas de la evaluación, leídas de pricing.yml. Un modelo sin tarifa falla: nunca se estima en cero.
class Captain::Eval::Pricing
  FILE = File.expand_path('pricing.yml', __dir__).freeze
  class UnknownModel < StandardError; end

  def initialize(file: FILE)
    @prices = YAML.safe_load_file(file).fetch('per_million_tokens')
  end

  def cost(model:, input_tokens:, cached_input_tokens:, output_tokens:)
    price = @prices.fetch(model.to_s) { raise UnknownModel, "Sin tarifa para #{model}" }
    cached = [cached_input_tokens.to_i, input_tokens.to_i].min
    uncached = input_tokens.to_i - cached
    ((uncached * price.fetch('input').to_d) + (cached * price.fetch('cached_input').to_d) +
      (output_tokens.to_i * price.fetch('output').to_d)) / 1_000_000
  end
end
