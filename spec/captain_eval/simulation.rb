module CaptainEval; end

# IA simulada de la batería. Se coloca en el borde del SDK de agentes: Captain sigue armando su contexto, ejecutando
# sus herramientas reales, descartando respuestas viejas y entregando por WhatsApp; solo el modelo es un guion.
module CaptainEval::RunnerHook
  def runner
    simulation = CaptainEval::Simulation.active
    return super unless simulation

    @runner ||= simulation.sdk_for(self)
  end
end

class CaptainEval::Simulation
  Result = Struct.new(:output, :context, :error) do
    def success? = error.nil?
  end

  class << self
    attr_accessor :active

    def install!
      return if Captain::Assistant::AgentRunnerService <= CaptainEval::RunnerHook

      Captain::Assistant::AgentRunnerService.prepend(CaptainEval::RunnerHook)
    end
  end

  # tokens: consumo que declara cada respuesta simulada (para probar el contador y el tope de gasto).
  def initialize(tokens: { input: 1800, cached: 1200, output: 60 })
    @steps = []
    @used = []
    @tokens = tokens
  end

  def activate
    self.class.install!
    self.class.active = self
    self
  end

  def deactivate = (self.class.active = nil)

  # Un guion por turno: se elige por el último texto que escribió el cliente en ese turno.
  def begin_attempt(item)
    pairs = item.fetch('turns').zip(item.fetch('sim')).reject { |turn, _step| turn.is_a?(Hash) && turn['wait'] }
    @steps = pairs.map { |turn, step| [turn_text(turn), step] }
    @used = []
  end

  def sdk_for(service)
    simulation = self
    Class.new do
      define_method(:run) { |input, context:, **| simulation.run(service, input, context) }
    end.new
  end

  def run(service, input, context)
    text = normalize(input)
    step = step_for(text)
    return failed_generation(context) if step['fail']

    wrapper = Agents::ToolContext.new(run_context: Agents::RunContext.new(context))
    available = service.send(:build_and_wire_agents).first.tools
    Array(step['tools']).each do |entry|
      name, params = entry.is_a?(Hash) ? entry.first : [entry, nil]
      execute(service, available, wrapper, name, params ? resolve(service, params) : params_for(name, text, step))
    end
    finish_step(service, step)
    Result.new({ 'response' => step['reply'].to_s }, context, nil)
  end

  private

  def finish_step(service, step)
    discard_if_newer_message(service)
    service.instance_variable_set(:@response_discarded, true) if step['discard']
    record_usage(service)
    add_extra_reply(service, step['extra_reply'])
  end

  def failed_generation(context) = Result.new(nil, context, ArgumentError.new('laboratorio: fallo de generación simulado'))

  # '$flow' es el formulario publicado del laboratorio de esa cuenta.
  def resolve(service, params)
    params.symbolize_keys.transform_values do |value|
      value == '$flow' ? WhatsappFlow.find_by!(account_id: service.instance_variable_get(:@assistant).account_id).id : value
    end
  end

  # Los adjuntos llegan como partes: se lee el texto (pie de foto o transcripción).
  def normalize(input)
    return input.to_s.strip unless input.is_a?(Array)

    input.select { |part| part[:type].to_s == 'text' }.pluck(:text).join(' ').strip
  end

  # El texto exacto del turno; una foto sin pie no tiene texto, y entonces el guion se toma por orden.
  def turn_text(turn)
    entry = Array(turn.is_a?(Hash) ? [turn] : turn).last
    entry.is_a?(Hash) ? (entry['transcription'] || entry['text']).to_s.strip : entry.to_s.strip
  end

  # Por orden de preferencia: el paso aún sin usar con ese texto, el de un adjunto sin texto, el mismo texto otra vez, cualquiera libre.
  def candidate_positions(text)
    free = @steps.each_index.select { |position| @used.exclude?(position) }
    same = ->(position) { @steps[position].first == text }
    [free.select(&same), free.select { |position| @steps[position].first.empty? }, @steps.each_index.select(&same), free].flatten
  end

  def step_for(text)
    index = candidate_positions(text).first
    raise "Sin guion simulado para: #{text}" unless index

    @used << index
    @steps[index].last
  end

  def execute(service, available, wrapper, name, params)
    tool = available.find { |item| item.name.to_s.split('--').last == name }
    raise "El guion pide una herramienta que no existe: #{name}" unless tool

    result = tool.execute(wrapper, **params)
    service.instance_variable_set(:@tool_executed, true)
    service.send(:track_handoff_usage, tool.name, tool.name, wrapper) if name == 'handoff'
    result
  end

  def params_for(name, input, step)
    case name
    when 'faq_lookup' then { query: input.to_s }
    when 'handoff'
      { reason: step.fetch('reason', 'El cliente necesita atención de una persona'), reason_category: 'customer_request',
        basis: 'customer_asked_or_accepted', customer_reply: step['customer_reply'] }.compact
    else {}
    end
  end

  # Igual que el SDK real al terminar: si llegó un mensaje nuevo mientras «pensaba», la respuesta se descarta.
  def discard_if_newer_message(service)
    return unless service.send(:message_burst_protection_active?)

    service.instance_variable_set(:@response_discarded, service.send(:newer_customer_message_arrived?))
  end

  # Solo para las pruebas de detección: una segunda respuesta pública por el mismo turno.
  def add_extra_reply(service, text)
    return if text.blank?

    conversation = service.instance_variable_get(:@conversation)
    conversation.messages.create!(account: conversation.account, inbox: conversation.inbox, message_type: :outgoing, content: text)
  end

  def record_usage(service)
    AiUsageEvent.create!(account_id: service.instance_variable_get(:@assistant).account_id, bucket: 'captain_responses', feature: 'captain_reply',
                         model: 'gpt-6-luna', provider: 'openai', input_tokens: @tokens.fetch(:input),
                         cached_input_tokens: @tokens.fetch(:cached), output_tokens: @tokens.fetch(:output),
                         usage_group_id: SecureRandom.uuid, created_at: Time.current)
  end
end
