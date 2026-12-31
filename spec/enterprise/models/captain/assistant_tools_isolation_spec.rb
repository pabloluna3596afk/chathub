require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# The tools-per-assistant values (0, 5, 20, 50): only the assistant's own enabled tools reach its model, each with a usable name.
RSpec.describe Captain::Assistant, 'tools the model receives' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:other_assistant) { create(:captain_assistant, account: account) }

  before { account.enable_features!(:custom_tools) }

  def custom_names(target) = target.send(:agent_tools).grep(Captain::Tools::HttpTool).map(&:name)

  [0, 5, 20, 50].each do |count|
    it "gives the model #{count} custom tools with different names of at most 64 characters" do
      create_list(:captain_custom_tool, count, account: account, assistant: assistant, title: 'Consultar pedido')

      names = custom_names(assistant)

      expect(names.size).to eq(count)
      expect(names.uniq.size).to eq(count)
      expect(names.map(&:length).max.to_i).to be <= 64
    end
  end

  it 'never shows a tool of another assistant, nor a disabled one' do
    create(:captain_custom_tool, account: account, assistant: other_assistant, title: 'Tool del otro')
    create(:captain_custom_tool, account: account, assistant: assistant, title: 'Apagada', enabled: false)
    own = create(:captain_custom_tool, account: account, assistant: assistant, title: 'Propia')

    expect(custom_names(assistant)).to eq([own.slug])
    expect(custom_names(other_assistant).size).to eq(1)
  end

  it 'a tool of another account is never reachable either' do
    foreign = create(:captain_custom_tool, title: 'Ajena')

    expect(custom_names(assistant)).not_to include(foreign.slug)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
