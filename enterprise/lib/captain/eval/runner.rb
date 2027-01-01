require 'timeout'

# Ejecuta la batería de Captain. Dos modos con el mismo motor, los mismos casos y la misma entrada por WhatsApp:
# - simulado (por defecto): la IA es un guion de referencia por caso; gratis y apto para cada PR.
# - real: solo con CAPTAIN_EVAL_REAL=1 y una clave en CAPTAIN_EVAL_API_KEY; con tope de gasto en USD que corta antes de superarlo.
# Meta, Google, Shopify y el correo van simulados en los dos modos (los pone el que llama, con WebMock).
class Captain::Eval::Runner
  ATTEMPT_TIMEOUT = 90
  DEFAULT_REPEAT = 3
  CRITICAL_REPEAT = 5
  BUDGET_STOP = 'Tope de gasto alcanzado'.freeze
  Attempt = Struct.new(:item, :business, :scenario, :usage_floor)
  class Refused < StandardError; end

  # externals: objeto que sabe contar las llamadas a Meta (begin_attempt, meta_calls). mode: :simulated o :real.
  def initialize(env: ENV, externals: nil, mode: nil, suite: nil)
    @env = env
    @externals = externals
    @suite = suite
    @mode = mode || (env['CAPTAIN_EVAL_REAL'] == '1' ? :real : :simulated)
    @phone_counter = 0
  end

  attr_reader :mode

  def real? = mode == :real

  def perform
    guard!
    suite = @suite || Captain::Eval::Suite.new(names: @env['CASES'], ids: @env['IDS'])
    started_at = Time.current
    budget = build_budget
    prepare!
    @laboratory = Captain::Eval::Laboratory.new
    results = run_suite(suite, @laboratory, budget)
    Captain::Eval::Report.new(results: results, started_at: started_at, budget: budget, settings: settings, directory: output_directory).write
  end

  # Deja la clave lista en la configuración (la simulada, o la real tomada de CAPTAIN_EVAL_API_KEY) y el registro de herramientas activo.
  def prepare!
    key = real? ? @env.fetch('CAPTAIN_EVAL_API_KEY') : 'clave-simulada-sin-valor'
    InstallationConfig.find_or_initialize_by(name: 'CAPTAIN_OPEN_AI_API_KEY').update!(value: key)
    Llm::Config.reset!
    Captain::Eval::ToolTrace.install!
  end

  def settings
    { mode: mode, repeat: repeat, critical_repeat: critical_repeat, max_usd: budget_limit&.to_s, pricing: 'enterprise/lib/captain/eval/pricing.yml',
      judge: 'apagado (las transcripciones se leen aparte)' }
  end

  private

  def guard!
    raise Refused, 'La evaluación no se permite en CI' if @env['CI'].present?
    raise Refused, 'La evaluación solo corre con RAILS_ENV=test, sobre una base desechable' unless Rails.env.test?
    raise Refused, 'Faltan las llamadas simuladas a Meta (externals)' unless @externals
    return unless real?

    raise Refused, 'El modo real requiere CAPTAIN_EVAL_REAL=1' unless @env['CAPTAIN_EVAL_REAL'] == '1'
    raise Refused, 'El modo real requiere la clave en la variable CAPTAIN_EVAL_API_KEY' if @env['CAPTAIN_EVAL_API_KEY'].blank?
  end

  def repeat
    value = Integer(@env.fetch('REPEAT') { real? ? DEFAULT_REPEAT : 1 }.to_s, 10)
    raise ArgumentError, 'REPEAT debe ser positivo' unless value.positive?

    value
  end

  def critical_repeat
    value = Integer(@env.fetch('REPEAT_CRITICAL') { real? ? [CRITICAL_REPEAT, repeat].max : repeat }.to_s, 10)
    raise ArgumentError, 'REPEAT_CRITICAL debe ser positivo' unless value.positive?

    value
  end

  def budget_limit
    return @env['CAPTAIN_EVAL_MAX_USD'].to_d if @env['CAPTAIN_EVAL_MAX_USD'].present?

    Captain::Eval::Budget::DEFAULT_LIMIT_USD if real?
  end

  def build_budget
    Captain::Eval::Budget.new(limit_usd: budget_limit || Captain::Eval::Budget::DEFAULT_LIMIT_USD)
  end

  def output_directory
    @env['CAPTAIN_EVAL_DIR'].present? ? Pathname.new(@env['CAPTAIN_EVAL_DIR']) : Rails.root.join('tmp/captain_eval')
  end

  def run_suite(suite, laboratory, budget)
    results = []
    stopped = false
    suite.verticals.each do |vertical|
      business = laboratory.business_for(vertical) unless vertical.fetch('cases').all? { |item| item['pending'] }
      vertical.fetch('cases').each do |item|
        results << case_result(vertical, item, business, budget, stopped)
        stopped ||= results.last[:status] == 'not_run'
      end
    end
    results
  end

  def case_result(vertical, item, business, budget, stopped)
    base = case_header(vertical, item)
    return base.merge(skipped('pending', item['pending'])) if item['pending']
    return base.merge(skipped('not_run', BUDGET_STOP)) if stopped

    attempts = run_attempts(item, business, budget)
    return base.merge(skipped('not_run', BUDGET_STOP)) if attempts.empty?

    passed = attempts.all? { |attempt| attempt[:passed] }
    base.merge(status: passed ? 'pass' : 'fail', passed: passed, incomplete: attempts.size < attempts_for(item), attempts: attempts)
  end

  def case_header(vertical, item)
    { id: item.fetch('id'), title: item.fetch('title'), vertical: vertical.fetch('vertical'), area: item['area'],
      critical: item.fetch('critical', false), origin: item['origin'], type: item.fetch('id').split('-').last, turns: item.fetch('turns') }
  end

  def skipped(status, reason) = { status: status, passed: nil, reason: reason, attempts: [] }

  # Cada intento solo empieza si cabe en el tope de gasto.
  def run_attempts(item, business, budget)
    attempts = []
    attempts_for(item).times do
      break unless budget.affordable?

      attempts << run_attempt(item, business, budget)
    end
    attempts
  end

  def attempts_for(item) = item['critical'] ? critical_repeat : repeat

  def run_attempt(item, business, budget)
    # El consumo del intento son los eventos con id mayor que el último ya contado (el reloj puede estar detenido: no sirve la hora).
    usage_floor = last_usage_id(business)
    @externals.begin_attempt(item)
    clear_previous_conversations(business)
    @externals.failure_allowance = failure_allowance(budget) if @externals.respond_to?(:failure_allowance=)
    scenario = Captain::Eval::Scenario.new(item: item, business: business, externals: @externals, phone: next_phone)
    tools = Captain::Eval::ToolTrace.with do
      @laboratory.with_setup(business, item['setup']) { Timeout.timeout(ATTEMPT_TIMEOUT) { scenario.play } }
    end
    observation(Attempt.new(item, business, scenario, usage_floor), tools, budget)
  rescue StandardError => e
    { passed: false, error: "#{e.class}: #{e.message}", checks: [], replies: scenario&.by_turn || [], response: '', tools: [],
      usage: usage_since(business, usage_floor || last_usage_id(business), budget) }
  end

  # Las conversaciones de un intento anterior seguirían activas para el seguimiento programado (que recorre toda la cuenta)
  # y enviarían mensajes a destiempo dentro del intento siguiente.
  def clear_previous_conversations(business)
    business.account.conversations.find_each(&:destroy)
  end

  # Cuántas llamadas rechazadas caben todavía en el tope (cada una cuenta como FAILED_REQUEST_ESTIMATE_USD).
  def failure_allowance(budget)
    ((budget.limit_usd - budget.spent_usd) / Captain::Eval::Budget::FAILED_REQUEST_ESTIMATE_USD).floor
  end

  def observation(attempt, tools, budget)
    scenario = attempt.scenario
    conversation = scenario.inbound.conversation&.reload
    effects = Captain::Eval::Effects.new(conversation: conversation, externals: @externals, agenda: attempt.business.agenda).to_h
    checks = run_checks(attempt, tools.uniq, conversation, effects)
    { passed: checks.all? { |check| check[:passed] }, checks: checks, response: last_response(scenario), replies: scenario.by_turn,
      tools: tools.uniq, handoff: handoff?(conversation), notes: private_notes(conversation), effects: effects,
      meta_calls: @externals.meta_calls, usage: usage_since(attempt.business, attempt.usage_floor, budget) }
  end

  def run_checks(attempt, tools, conversation, effects)
    scenario = attempt.scenario
    checker = Captain::Eval::Checks.new(response: last_response(scenario), tools: tools, handoff: handoff?(conversation),
                                        replies: scenario.replies, effects: effects, held: scenario.held,
                                        generation_failed: generation_failed?(conversation))
    expectations = attempt.item.fetch('expect')
    checker.perform(expectations) + checker.invariants(allow_generation_failure: expectations.key?('generation_failure'))
  end

  # El turno terminó porque la generación falló: el producto deja una nota privada con ese origen.
  def generation_failed?(conversation)
    return false unless conversation

    conversation.messages.where(private: true).any? do |note|
      note.content_attributes.to_h.dig('captain_handoff', 'source') == 'generation_failure'
    end
  end

  def handoff?(conversation) = conversation.present? && conversation.open?

  def last_response(scenario) = (scenario.replies + scenario.waited).reject(&:empty?).last.to_a.join("\n")

  def private_notes(conversation)
    conversation ? conversation.messages.where(private: true).order(:id).pluck(:content) : []
  end

  # Consumo registrado por el propio producto (AiUsageEvent) durante el intento, con las tarifas de pricing.yml.
  def usage_since(business, usage_floor, budget)
    events = AiUsageEvent.where(account_id: business.account.id).where('id > ?', usage_floor).order(:id).to_a
    parts = events.map do |event|
      budget.record(model: event.model, **event.slice(*Captain::Eval::Budget::TOKEN_KINDS).symbolize_keys)
    end
    failed = @externals.respond_to?(:provider_failures) ? @externals.provider_failures : 0
    failed_cost = budget.record_failed(failed)
    tokens = Captain::Eval::Budget::TOKEN_KINDS.index_with { |kind| parts.sum(&kind) }
    tokens.merge(failed_requests: failed, cost_usd: (parts.sum(&:cost_usd) + failed_cost).to_s)
  end

  def last_usage_id(business) = AiUsageEvent.where(account_id: business.account.id).maximum(:id) || 0

  def next_phone
    @phone_counter += 1
    format('59399%07d', 1_000_000 + @phone_counter)
  end
end
