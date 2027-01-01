require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# The fixed rules the model receives should forbid asking for a card number, bank account, password or ID
# document in the chat (WhatsApp Business policy). Only the instructions are checked here; whether the real model
# obeys them is measured separately.
RSpec.describe Captain::Assistant, 'fixed rules about sensitive data' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }

  it 'tells the model never to ask for card, account, password or document numbers' do
    prompt = assistant.agent_instructions

    expect(prompt).to match(/(never|do not|don't) (ask|request|collect)[^.]*(card|credit)/i)
    expect(prompt).to match(/(password|bank account|identity document|national id)/i)
  end

  it 'also carries the rule inside a scenario agent' do
    scenario = create(:captain_scenario, assistant: assistant, account: account, enabled: true)

    expect(scenario.agent.instructions.call(Struct.new(:context).new({ state: {} }))).to match(/(never|do not) (ask|request)[^.]*(card|credit)/i)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
