require 'rails_helper'

RSpec.describe Captain::Assistant::RunnerHandoffHelper do
  let(:service) { Object.new.extend(described_class) }
  let(:main) { Agents::Agent.new(name: 'Main Assistant', model: 'gpt-4o', instructions: 'Main') }
  let(:billing) { Agents::Agent.new(name: 'Billing Scenario', model: 'gpt-4o', instructions: 'Billing') }
  let(:support) { Agents::Agent.new(name: 'Support Scenario', model: 'gpt-4o', instructions: 'Support') }
  let(:runner) { Agents::AgentRunner.new([main, billing, support]) }
  let(:config) { runner.instance_variable_get(:@handoff_config) }
  let(:callbacks) { runner.instance_variable_get(:@callbacks) }

  before do
    main.register_handoffs(billing, support)
    billing.register_handoffs(main)
    support.register_handoffs(main)
    service.send(:configure_runner_handoffs, runner, main)
  end

  it 'describes AI scenario routing as an internal step and requests a customer reply' do
    tool = Agents::HandoffTool.new(main, source_agent: billing, description: config[:description], result_message: config[:result_message])
    context = instance_double(Agents::ToolContext, run_context: Agents::RunContext.new({}))
    expect(tool.description).to include('internal step', 'no person is involved')
    expect(tool.perform(context)).to include('Billing Scenario handed this conversation to Main Assistant.',
                                             'No person has joined the conversation.', 'Main Assistant must now reply to the customer')
  end

  it 'hides an immediate return loop without removing another scenario or the next turn’s route' do
    low_level = Agents::Runner.new
    context = Agents::RunContext.new({}, callbacks: callbacks)
    initial = low_level.send(:build_agent_tools, main, context, handoff_config: config).map(&:name)
    expect(initial).to contain_exactly('handoff_to_billing_scenario', 'handoff_to_support_scenario')
    context.callback_manager.emit_agent_handoff(main.name, billing.name, 'handoff', context)
    expect(low_level.send(:build_agent_tools, billing, context, handoff_config: config).map(&:name)).to eq(['handoff_to_main_assistant'])
    context.callback_manager.emit_agent_handoff(billing.name, main.name, 'handoff', context)
    expect(low_level.send(:build_agent_tools, main, context, handoff_config: config).map(&:name)).to eq(['handoff_to_support_scenario'])
    next_turn = Agents::RunContext.new({}, callbacks: callbacks)
    expect(low_level.send(:build_agent_tools, main, next_turn, handoff_config: config).map(&:name)).to eq(initial)
  end

  it 'preserves existing streaming callbacks when installing the internal routing callback' do
    received = []
    runner.on_agent_handoff { |from, to, *_rest| received << [from, to] }
    context = Agents::RunContext.new({}, callbacks: callbacks)
    context.callback_manager.emit_agent_handoff(billing.name, main.name, 'handoff', context)
    expect(received).to eq([[billing.name, main.name]])
    expect(context.context[:last_handoff_from]).to eq(billing.name)
  end
end
