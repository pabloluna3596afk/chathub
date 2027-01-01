require 'rails_helper'
require_relative 'support'

# Con el reloj detenido (los casos con hora simulada), dos intentos empiezan a la misma hora: el consumo de cada uno se cuenta por id de
# evento, no por hora, o el segundo sumaría el primero.
RSpec.describe 'Consumo por intento de la batería' do # rubocop:disable RSpec/DescribeClass
  after { CaptainEval::Support.reset! }

  it 'counts only the events of each attempt, also when both start at the same simulated time' do
    runner = CaptainEval::Support.simulated_runner(env: { 'REPEAT' => '3', 'REPEAT_CRITICAL' => '3', 'IDS' => 'citas-A1' })
    data = JSON.parse(File.read(runner.perform[:json]))
    attempts = data['cases'].sole['attempts']

    expect(attempts.size).to eq(3)
    expect(attempts.map { |attempt| attempt['usage']['input_tokens'] }).to eq([1800, 1800, 1800])
  end
end
