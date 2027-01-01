# Lanza la batería: simulada por defecto; real solo con CAPTAIN_EVAL_REAL=1 (la clave y el tope los valida el Runner).
class Captain::Eval::Launcher
  class Refused < StandardError; end

  SIMULATED_SPEC = 'spec/captain_eval/battery_spec.rb'.freeze
  REAL_SPEC = 'spec/captain_eval/battery_real_spec.rb'.freeze

  def initialize(env: ENV, shell: Kernel, output: $stdout)
    @env = env
    @shell = shell
    @output = output
  end

  def real? = @env['CAPTAIN_EVAL_REAL'] == '1'

  def command = [{ 'RAILS_ENV' => 'test' }, 'bundle', 'exec', 'rspec', real? ? REAL_SPEC : SIMULATED_SPEC]

  def perform
    raise Refused, 'La evaluación no se permite en CI' if @env['CI'].present?

    @output.puts "Modo #{real? ? 'REAL (consume IA con tope de gasto)' : 'simulado (sin gasto)'}: #{command.last}"
    @shell.system(*command) || raise(Refused, 'La batería terminó con fallos o no pudo correr')
  end
end
