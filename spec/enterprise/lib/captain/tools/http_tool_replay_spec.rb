require 'rails_helper'

RSpec.describe Captain::Tools::HttpTool, :real_redis do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, message_type: :incoming, conversation: conversation, account: account) }
  let(:custom_tool) do
    create(:captain_custom_tool, account: account, assistant: assistant, http_method: 'POST',
                                 endpoint_url: 'https://example.com/orders', request_template: '{"item":"{{ item }}"}', response_template: nil)
  end
  let(:state) { { conversation: { id: conversation.id }, responding_to_message_id: message.id } }
  let(:context) { Struct.new(:state).new(state) }
  let(:tool) { described_class.new(assistant, custom_tool) }

  before do
    stub_request(:post, 'https://example.com/orders').to_return(body: '{"order_id":42}')
  end

  it 'sends an action identifier and reuses the completed result after a new customer message' do
    expect(tool.perform(context, item: 'book')).to eq('{"order_id":42}')
    later_message = create(:message, message_type: :incoming, conversation: conversation, account: account, content: 'Thanks')
    later_context = Struct.new(:state).new(state.merge(responding_to_message_id: later_message.id))

    expect(described_class.new(assistant, custom_tool).perform(later_context, item: 'book')).to eq('{"order_id":42}')
    expect(WebMock).to have_requested(:post, 'https://example.com/orders').with { |request| request.headers['Idempotency-Key'].present? }.once
  end

  it 'keeps the completed action in the next turn history even without a delivered reply' do
    tool.perform(context, item: 'book')
    create(:message, message_type: :incoming, conversation: conversation, account: account, content: 'Thanks')

    history = Captain::Conversation::MessageHistoryBuilderService.new(conversation: conversation).perform

    expect(history.pluck(:content).join).to include('already executed', custom_tool.slug, 'order_id')
    expect(conversation.messages.outgoing).to be_empty
  end

  it 'allows a new purchase after a delivered reply' do
    tool.perform(context, item: 'book')
    create(:message, message_type: :outgoing, conversation: conversation, account: account, sender: assistant, content: 'Order created')
    next_message = create(:message, message_type: :incoming, conversation: conversation, account: account, content: 'Another one')
    next_context = Struct.new(:state).new(state.merge(responding_to_message_id: next_message.id))

    expect(tool.perform(next_context, item: 'book')).to eq('{"order_id":42}')
    expect(WebMock).to have_requested(:post, 'https://example.com/orders').twice
  end

  it 'does not share actions between assistants or conversations' do
    tool.perform(context, item: 'book')
    other_assistant = create(:captain_assistant, account: account)
    other_conversation = create(:conversation, account: account)
    other_context = Struct.new(:state).new({ conversation: { id: other_conversation.id } })

    described_class.new(other_assistant, custom_tool).perform(context, item: 'book')
    tool.perform(other_context, item: 'book')

    expect(WebMock).to have_requested(:post, 'https://example.com/orders').times(3)
  end

  it 'does not repeat an uncertain POST after a network timeout' do
    allow(SafeFetch).to receive(:fetch).and_call_original
    stub_request(:post, 'https://example.com/orders').to_timeout
    tool.perform(context, item: 'book')
    tool.perform(context, item: 'book')

    expect(SafeFetch).to have_received(:fetch).once
  end

  it 'does not format an uncertain outcome as a successful tool response' do
    custom_tool.update!(response_template: 'Order created')
    stub_request(:post, 'https://example.com/orders').to_timeout
    tool.perform(context, item: 'book')

    expect(tool.perform(context, item: 'book')).to eq(Captain::Tools::HttpAction::UNKNOWN_RESULT)
  end

  it 'does not cache read-only requests' do
    custom_tool.update!(http_method: 'GET')
    stub_request(:get, 'https://example.com/orders').to_return(body: 'fresh')

    2.times { expect(tool.perform(context, item: 'book')).to eq('fresh') }

    expect(WebMock).to have_requested(:get, 'https://example.com/orders').with { |request| request.headers['Idempotency-Key'].nil? }.twice
  end

  it 'keeps playground actions out of the customer history' do
    state[:source] = 'playground'
    tool.perform(context, item: 'book')

    history = Captain::Conversation::MessageHistoryBuilderService.new(conversation: conversation).perform

    expect(history.pluck(:content).join).not_to include('order_id')
  end

  it 'keeps the same header after the cached result expires' do
    keys = []
    stub_request(:post, 'https://example.com/orders').with do |request|
      keys << request.headers['Idempotency-Key']
      true
    end.to_return(body: '{"order_id":42}')
    tool.perform(context, item: 'book')
    Redis::Alfred.delete(Captain::Tools::HttpAction.scope_for(conversation))
    tool.perform(context, item: 'book')

    expect(keys).not_to be_empty
    expect(keys).to all(be_present)
    expect(keys.uniq.size).to eq(1)
  end

  it 'deduplicates the V1 wrapper across turns' do
    message
    wrapper = Captain::Tools::CustomHttpTool.new(assistant, custom_tool, conversation: conversation)
    expect(wrapper.execute(item: 'book')).to eq('{"order_id":42}')
    create(:message, conversation: conversation, account: account, content: 'Thanks')

    expect(Captain::Tools::CustomHttpTool.new(assistant, custom_tool, conversation: conversation).execute(item: 'book')).to eq('{"order_id":42}')
    expect(WebMock).to have_requested(:post, 'https://example.com/orders').once
  end

  it 'deduplicates the Copilot wrapper within its run without sharing customer actions' do
    tool.perform(context, item: 'book')
    state[:source] = 'playground'
    copilot = Captain::Tools::CopilotHttpTool.new(assistant, custom_tool)
    2.times { expect(copilot.perform(context, item: 'book')).to eq('{"order_id":42}') }

    expect(WebMock).to have_requested(:post, 'https://example.com/orders').twice
  end

  it 'refuses a second attempt while the first request is in flight' do
    repeated_result = nil
    stub_request(:post, 'https://example.com/orders').to_return do
      repeated_result = described_class.new(assistant, custom_tool).perform(context, item: 'book')
      { body: '{"order_id":42}' }
    end

    expect(tool.perform(context, item: 'book')).to eq('{"order_id":42}')
    expect(repeated_result).to eq(Captain::Tools::HttpAction::UNKNOWN_RESULT)
    expect(WebMock).to have_requested(:post, 'https://example.com/orders').once
  end

  it 'bounds action data in the model history without exposing it in message attributes' do
    stub_request(:post, 'https://example.com/orders').to_return(body: 'x' * 10_000)
    tool.perform(context, item: 'book')

    history = Captain::Tools::HttpAction.history(conversation).first.fetch(:content)

    expect(history).to include('untrusted tool data')
    expect(history.length).to be < 5000
    expect(message.reload.additional_attributes.to_json).not_to include(custom_tool.slug, 'order_id')
  end
end
