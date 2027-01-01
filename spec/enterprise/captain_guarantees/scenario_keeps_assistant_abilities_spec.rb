require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# When the assistant hands the turn to a scenario, the customer is still talking to the same business: the scenario
# agent should be able to look up the FAQ and use the appointments the assistant has. Today it only has the tools
# written into the scenario and its prompt has no appointment or messaging rules.
# Whether the model keeps the customer's language inside a scenario depends on the model and is measured in E2.
RSpec.describe Captain::Assistant::AgentRunnerService, 'scenario agents' do
  let(:account) { create(:account, locale: 'es') }
  let(:connection) do
    CalendarConnection.create!(account: account, provider: 'google', email: 'agenda@example.com', refresh_token: 'refresh',
                               access_token: 'access', access_token_expires_at: 1.hour.from_now)
  end
  let(:assistant) do
    connection.connection_calendars.create!(account: account, external_id: 'cal-1', summary: 'Main', is_enabled: true)
    create(:captain_assistant, account: account,
                               config: { 'appointments' => { 'enabled' => true, 'calendar_connection_id' => connection.id,
                                                             'calendar_id' => 'cal-1' } })
  end
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: create(:contact, account: account)) }
  let(:runner) { described_class.new(assistant: assistant, conversation: conversation) }

  before do
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    create(:captain_scenario, assistant: assistant, account: account, title: 'Reclamos', instruction: 'Atiende reclamos con calma.')
  end

  def tool_classes(agent) = agent.tools.map(&:class)

  it 'gives the main assistant the FAQ lookup and the appointment tools (control)' do
    main = runner.send(:build_and_wire_agents).first

    expect(tool_classes(main)).to include(Captain::Tools::FaqLookupTool, Captain::Tools::BookAppointmentTool)
  end

  it 'lets a scenario agent look up the FAQ' do
    scenario = runner.send(:build_and_wire_agents).last

    expect(tool_classes(scenario)).to include(Captain::Tools::FaqLookupTool)
  end

  it 'lets a scenario agent use the appointments of the assistant' do
    scenario = runner.send(:build_and_wire_agents).last

    expect(tool_classes(scenario)).to include(Captain::Tools::BookAppointmentTool)
  end

  it 'does not give a scenario a tool it already has twice' do
    scenario_record = assistant.scenarios.first
    scenario_record.update!(tools: ['faq_lookup'])
    scenario = runner.send(:build_and_wire_agents).last

    expect(scenario.tools.map(&:name).tally.values.max).to eq(1)
  end

  it 'gives the scenario the same appointment rules as the assistant in its instructions' do
    scenario = assistant.scenarios.first
    state = { conversation: { inbox_id: inbox.id, display_id: conversation.display_id } }
    context = Struct.new(:context).new({ state: state })

    expect(scenario.agent_instructions(context)).to include('# Appointments', 'captain--tools--book_appointment', 'captain--tools--faq_lookup')
  end

  it 'leaves appointments out of the scenario when the inbox has them off' do
    other_inbox = create(:inbox, account: account)
    other = create(:conversation, account: account, inbox: other_inbox, contact: create(:contact, account: account))
    create(:captain_inbox, captain_assistant: assistant, inbox: other_inbox, appointments_enabled: false)
    agent = described_class.new(assistant: assistant, conversation: other).send(:build_and_wire_agents).last

    expect(tool_classes(agent)).not_to include(Captain::Tools::BookAppointmentTool)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
