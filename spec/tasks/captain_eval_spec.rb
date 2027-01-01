require 'rails_helper'

RSpec.describe 'captain:eval' do # rubocop:disable RSpec/DescribeClass
  let(:task) { Rake::Task['captain:eval'] }
  let(:launcher) { instance_double(Captain::Eval::Launcher) }

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?('captain:eval')
    task.reenable
    allow(Captain::Eval::Launcher).to receive(:new).and_return(launcher)
  end

  it 'delegates to the launcher' do
    allow(launcher).to receive(:perform)
    task.invoke
    expect(launcher).to have_received(:perform)
  end

  it 'aborts with the launcher message when it refuses' do
    allow(launcher).to receive(:perform).and_raise(Captain::Eval::Launcher::Refused, 'La evaluación no se permite en CI')
    expect { task.invoke }.to raise_error(SystemExit).and output(/CI/).to_stderr
  end
end
