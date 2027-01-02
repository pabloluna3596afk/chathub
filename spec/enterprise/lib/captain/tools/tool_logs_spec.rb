require 'rails_helper'

RSpec.describe 'Captain tool logs' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:log) { StringIO.new }
  let(:logger) { ActiveSupport::Logger.new(log).tap { |item| item.level = Logger::INFO } }
  let(:text) { 'SAMPLE_CUSTOMER_TEXT' }

  before { Rails.logger.broadcast_to(logger) }

  after { Rails.logger.stop_broadcasting_to(logger) }

  it 'logs the length of a knowledge search, not the text' do
    create(:installation_config, name: 'CAPTAIN_OPEN_AI_API_KEY', value: 'test-key')
    embedding_service = instance_double(Captain::Llm::EmbeddingService, get_embedding: Array.new(1536, 0.1), get_embeddings: [Array.new(1536, 0.1)])
    allow(Captain::Llm::EmbeddingService).to receive(:new).and_return(embedding_service)

    Captain::Tools::FaqLookupTool.new(assistant).perform(Struct.new(:state).new({}), query: text)

    expect(log.string).to include("query_length=>#{text.length}").or include("query_length: #{text.length}")
    expect(log.string).not_to include(text)
  end

  it 'logs the length of a handoff reason, not the text' do
    context = Struct.new(:state).new({ conversation: { id: conversation.id } })
    allow_any_instance_of(Captain::Tools::HandoffTool).to receive(:trigger_handoff).and_return(:completed) # rubocop:disable RSpec/AnyInstance

    Captain::Tools::HandoffTool.new(assistant).perform(context, reason: text, reason_category: 'customer_request')

    expect(log.string).to include('tool_handoff')
    expect(log.string).not_to include(text)
  end

  it 'logs the length of a resolution reason, not the text' do
    context = Struct.new(:state).new({ conversation: { id: conversation.id } })

    Captain::Tools::ResolveConversationTool.new(assistant).perform(context, reason: text)

    expect(log.string).to include('resolve_conversation')
    expect(log.string).not_to include(text)
  end
end
