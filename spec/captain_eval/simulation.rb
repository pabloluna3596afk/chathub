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
    @steps = {}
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
    @steps = item.fetch('turns').zip(item.fetch('sim')).to_h { |turn, step| [normalize(Array(turn).last), step] }
  end

  def sdk_for(service)
    simulation = self
    Class.new do
      define_method(:run) { |input, context:, **| simulation.run(service, input, context) }
    end.new
  end

  def run(service, input, context)
    step = @steps.fetch(normalize(input)) { raise "Sin guion simulado para: #{input}" }
    tools = Array(step['tools'])
    wrapper = Agents::ToolContext.new(run_context: Agents::RunContext.new(context))
    available = service.send(:build_and_wire_agents).first.tools
    tools.each { |name| execute(service, available, wrapper, name, params_for(name, input, step)) }
    discard_if_newer_message(service)
    service.instance_variable_set(:@response_discarded, true) if step['discard']
    record_usage(service)
    add_extra_reply(service, step['extra_reply'])
    Result.new({ 'response' => step['reply'].to_s }, context, nil)
  end

  private

  def normalize(text) = text.to_s.strip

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
    when 'handoff' then { reason: step.fetch('reason', 'El cliente necesita atención de una persona'), reason_category: 'customer_request' }
    else raise "Sin parámetros de referencia para la herramienta #{name}"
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
