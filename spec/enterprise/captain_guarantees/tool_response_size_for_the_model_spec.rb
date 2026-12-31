require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# A tool may return up to 1 MB (about 250 000 tokens) straight to the model, more than its context window.
RSpec.describe Captain::Tools::HttpTool, 'response size handed to the model' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:custom_tool) do
    create(:captain_custom_tool, account: account, http_method: 'GET', endpoint_url: 'https://example.com/catalog', response_template: nil)
  end
  let(:tool) { described_class.new(assistant, custom_tool) }
  let(:tool_context) { Struct.new(:state).new({}) }

  it 'keeps what reaches the model small enough for its context window (about 20 000 characters)' do
    stub_request(:get, 'https://example.com/catalog').to_return(status: 200, body: 'x' * 500_000)

    expect(tool.perform(tool_context).size).to be <= 20_500
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
