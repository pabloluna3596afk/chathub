require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::Tools::HttpTool, 'availability before the request' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:tool_context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:unavailable) { described_class::UNAVAILABLE }

  before do
    allow(Resolv).to receive(:getaddresses).and_call_original
    allow(Resolv).to receive(:getaddresses).with('example.com').and_return(['93.184.216.34'])
  end

  def loaded_tool(**attributes)
    record = create(:captain_custom_tool, account: account, assistant: assistant, endpoint_url: 'https://example.com/items',
                                          response_template: nil, **attributes)
    [record, record.tool(assistant)]
  end

  it 'runs a tool that is still enabled' do
    stub_request(:get, 'https://example.com/items').to_return(body: 'list')
    _record, tool = loaded_tool

    expect(tool.perform(tool_context)).to eq('list')
  end

  it 'does not send a GET request after the tool was disabled' do
    record, tool = loaded_tool
    record.update!(enabled: false)

    expect(tool.perform(tool_context)).to eq(unavailable)
    expect(WebMock).not_to have_requested(:get, 'https://example.com/items')
  end

  it 'does not send a POST request after the tool was disabled' do
    record, tool = loaded_tool(http_method: 'POST', request_template: '{"a":1}')
    record.update!(enabled: false)

    expect(tool.perform(tool_context)).to eq(unavailable)
    expect(WebMock).not_to have_requested(:post, 'https://example.com/items')
  end

  it 'does not send a request after the tool was deleted' do
    record, tool = loaded_tool
    record.destroy!

    expect(tool.perform(tool_context)).to eq(unavailable)
    expect(WebMock).not_to have_requested(:get, 'https://example.com/items')
  end

  it 'does not send a request after the tool moved to another assistant' do
    record, tool = loaded_tool
    Captain::CustomTool.where(id: record.id).update_all(assistant_id: create(:captain_assistant, account: account).id) # rubocop:disable Rails/SkipsModelValidations

    expect(tool.perform(tool_context)).to eq(unavailable)
    expect(WebMock).not_to have_requested(:get, 'https://example.com/items')
  end

  it 'logs the class and status of a transport error, not the text the other service returned' do
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log).tap { |item| item.level = Logger::INFO }
    Rails.logger.broadcast_to(logger)
    stub_request(:get, 'https://example.com/items').to_return(status: [400, 'rejected SAMPLE_REMOTE_TEXT'])
    _record, tool = loaded_tool

    expect(tool.perform(tool_context)).to eq('An error occurred while executing the request')
    expect(log.string).to include('SafeFetch::HttpError (400)')
    expect(log.string).not_to include('SAMPLE_REMOTE_TEXT')
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
