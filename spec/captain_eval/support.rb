require 'tmpdir'
module CaptainEval; end

require_relative 'externals'
require_relative 'simulation'
require_relative 'privacy_setup'

# Arma el entorno de una corrida: Meta y demás servicios simulados con WebMock; en modo simulado, también la IA.
module CaptainEval::Support
  # Deja el proceso como estaba: sin esto, la simulación seguiría activa en las pruebas que corren después.
  def self.reset!
    CaptainEval::Simulation.active = nil
    CaptainEval::Externals.current = nil
    Llm::Config.reset!
  end

  def self.simulated_runner(env: {}, suite: nil, mode: :simulated, tokens: nil)
    simulation = (tokens ? CaptainEval::Simulation.new(tokens: tokens) : CaptainEval::Simulation.new).activate
    externals = CaptainEval::Externals.new(simulation: simulation).install
    runner = Captain::Eval::Runner.new(env: { 'CAPTAIN_EVAL_DIR' => Dir.mktmpdir('captain-eval') }.merge(env), externals: externals, mode: mode,
                                       suite: suite)
    runner.prepare! unless mode == :real && env['CAPTAIN_EVAL_API_KEY'].blank?
    runner
  end
end

# Modo real: Meta, Google, Shopify y el correo siguen simulados; solo se abre la red hacia OpenAI. Sin variable ni clave, no corre.
module CaptainEval::Support
  def self.real_runner(env: ENV)
    WebMock.disable_net_connect!(allow: 'api.openai.com', allow_localhost: true)
    externals = CaptainEval::Externals.new.install
    Captain::Eval::Runner.new(env: env.to_h, externals: externals, mode: :real)
  end

  # Un suite con un solo caso del laboratorio, cuyo guion simulado se puede alterar para provocar un fallo.
  def self.suite_for(id)
    suite = Captain::Eval::Suite.new(ids: id)
    yield suite.cases_by_reference.sole if block_given?
    suite
  end
end
