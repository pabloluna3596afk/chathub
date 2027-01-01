# Tope de gasto de una corrida real. Corta ANTES de superarlo: cada intento se reserva con el coste
# del intento más caro visto hasta ahora (o una estimación inicial) y no empieza si no cabe.
class Captain::Eval::Budget
  DEFAULT_LIMIT_USD = BigDecimal(5)
  FIRST_ATTEMPT_ESTIMATE_USD = '0.02'.to_d
  # Una llamada que el proveedor rechazó puede haberse cobrado igual: cada una cuenta contra el tope con esta estimación.
  FAILED_REQUEST_ESTIMATE_USD = '0.01'.to_d
  TOKEN_KINDS = %i[input_tokens cached_input_tokens cache_write_input_tokens output_tokens].freeze
  Usage = Struct.new(*TOKEN_KINDS, :cost_usd)

  attr_reader :limit_usd, :spent_usd, :tokens, :failed_requests

  def initialize(limit_usd:, pricing: Captain::Eval::Pricing.new)
    @limit_usd = limit_usd.to_d
    raise ArgumentError, 'El tope de gasto debe ser positivo' unless @limit_usd.positive?

    @pricing = pricing
    @spent_usd = 0.to_d
    @largest_attempt = 0.to_d
    @tokens = TOKEN_KINDS.index_with(0)
    @failed_requests = 0
  end

  def affordable?
    spent_usd + reserve_usd <= limit_usd
  end

  def reserve_usd
    @largest_attempt.zero? ? FIRST_ATTEMPT_ESTIMATE_USD : @largest_attempt
  end

  # Llamadas rechazadas (error del proveedor, reintentos incluidos): no traen consumo, pero se cuentan al tope.
  def record_failed(count)
    return 0.to_d if count.zero?

    cost = FAILED_REQUEST_ESTIMATE_USD * count
    @spent_usd += cost
    @failed_requests += count
    cost
  end

  # Suma el consumo real de un intento y devuelve su detalle.
  # tokens: input_tokens, cached_input_tokens, output_tokens y, si se conoce, cache_write_input_tokens.
  def record(model:, **tokens)
    tokens = { cache_write_input_tokens: 0 }.merge(tokens)
    cost = @pricing.cost(model: model, **tokens)
    @spent_usd += cost
    @largest_attempt = [@largest_attempt, cost].max
    tokens.each { |kind, amount| @tokens[kind] += amount }
    Usage.new(*tokens.values_at(*TOKEN_KINDS), cost)
  end
end
