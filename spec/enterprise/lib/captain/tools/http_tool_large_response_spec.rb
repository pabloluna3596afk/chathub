require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# a service that answers with far more than the model can read must not flood the model nor break the turn.
RSpec.describe Captain::Tools::HttpTool, 'with an enormous response' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:custom_tool) do
    create(:captain_custom_tool, account: account, http_method: 'GET', endpoint_url: 'https://example.com/catalog', response_template: nil)
  end
  let(:tool) { described_class.new(assistant, custom_tool) }
  let(:tool_context) { Struct.new(:state).new({}) }

  it 'gives the model the generic error when the response passes the download limit' do
    stub_request(:get, 'https://example.com/catalog').to_return(status: 200, body: 'x' * (described_class::MAX_RESPONSE_SIZE + 10_000))

    result = tool.perform(tool_context)

    expect(result).to eq('An error occurred while executing the request')
  end

  it 'cuts a response that is under the download limit but too long for the model, with a notice' do
    stub_request(:get, 'https://example.com/catalog').to_return(status: 200, body: 'x' * (described_class::MAX_RESPONSE_SIZE - 10))

    result = tool.perform(tool_context)

    expect(result).to start_with('x' * described_class::MAX_RESULT_CHARACTERS)
    expect(result).to end_with(described_class::RESULT_CUT_NOTICE)
    expect(result.size).to be < described_class::MAX_RESULT_CHARACTERS + 300
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
