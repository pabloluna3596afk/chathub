require 'rails_helper'

RSpec.describe Captain::Eval::Launcher do
  def launcher(env, success: true)
    shell = class_double(Kernel, system: success)
    [described_class.new(env: env, shell: shell, output: StringIO.new), shell]
  end

  it 'runs the simulated battery by default, in the test environment' do
    subject, shell = launcher({})
    subject.perform
    expect(shell).to have_received(:system).with({ 'RAILS_ENV' => 'test' }, 'bundle', 'exec', 'rspec', 'spec/captain_eval/battery_spec.rb')
  end

  it 'runs the real battery only with CAPTAIN_EVAL_REAL=1' do
    subject, shell = launcher({ 'CAPTAIN_EVAL_REAL' => '1' })
    subject.perform
    expect(shell).to have_received(:system).with({ 'RAILS_ENV' => 'test' }, 'bundle', 'exec', 'rspec', 'spec/captain_eval/battery_real_spec.rb')
    expect(launcher({ 'CAPTAIN_EVAL_REAL' => 'true' }).first).not_to be_real
  end

  it 'refuses in CI without running anything' do
    subject, shell = launcher({ 'CI' => 'true' })
    expect { subject.perform }.to raise_error(described_class::Refused, /CI/)
    expect(shell).not_to have_received(:system)
  end

  it 'fails when the battery fails' do
    subject, = launcher({}, success: false)
    expect { subject.perform }.to raise_error(described_class::Refused, /fallos/)
  end

  it 'never prints the key' do
    output = StringIO.new
    described_class.new(env: { 'CAPTAIN_EVAL_REAL' => '1', 'CAPTAIN_EVAL_API_KEY' => 'secreto-falso' }, shell: class_double(Kernel, system: true),
                        output: output).perform
    expect(output.string).not_to include('secreto-falso')
  end
end
