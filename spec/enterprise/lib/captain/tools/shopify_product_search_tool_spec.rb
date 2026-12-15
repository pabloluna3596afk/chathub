require 'rails_helper'

RSpec.describe Captain::Tools::ShopifyProductSearchTool do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:tool) { described_class.new(assistant) }
  let(:access) { instance_double(Shopify::Catalog::Access, eligible?: true) }

  before do
    allow(Shopify::Catalog::Access).to receive(:new).with(account: account).and_return(access)
  end

  it 'is a read-only tool and is absent until explicitly enabled' do
    expect(tool.read_only?).to be(true)
    expect(assistant.available_tool_ids).not_to include('shopify_product_search')
    expect(assistant.send(:agent_tools)).not_to include(an_instance_of(described_class))
    expect(tool.perform(nil, query: 'Camisa')).to include('unavailable')
    expect(assistant.agent_instructions).not_to include('# Shopify Product Information')
  end

  it 'is offered to the assistant and scenarios when enabled and eligible' do
    assistant.update!(config: assistant.config.merge('shopify_catalog' => { 'enabled' => true, 'source' => 'live' }))
    expect(assistant.available_tool_ids).to include('shopify_product_search')
    expect(assistant.send(:agent_tools)).to include(an_instance_of(described_class))
    scenario = create(:captain_scenario, assistant: assistant, account: account,
                                         instruction: 'Use [products](tool://shopify_product_search)')
    expect(scenario.send(:agent_tools)).to include(an_instance_of(described_class))
    expect(assistant.agent_instructions).to include('captain--tools--shopify_product_search', '# Shopify Product Information')
    expect(scenario.agent_instructions).to include('# Shopify Product Information')
  end

  it 'rechecks eligibility when a previously offered tool executes' do
    assistant.update!(config: assistant.config.merge('shopify_catalog' => { 'enabled' => true, 'source' => 'live' }))
    allow(access).to receive(:eligible?).and_return(false)
    expect(Shopify::Catalog::Search).not_to receive(:new)
    expect(tool.perform(nil, query: 'Camisa')).to include('unavailable')
    expect(assistant.available_tool_ids).not_to include('shopify_product_search')
  end

  it 'returns compact search data as JSON using the selected source' do
    assistant.update!(config: assistant.config.merge('shopify_catalog' => { 'enabled' => true, 'source' => 'synced' }))
    search = instance_double(Shopify::Catalog::Search, perform: { products: [], source: 'synced', reconnect_required: false })
    allow(Shopify::Catalog::Search).to receive(:new).with(access: access, source: 'synced').and_return(search)
    expect(JSON.parse(tool.perform(nil, query: 'CAM-M'))).to include('source' => 'synced')
    expect(search).to have_received(:perform).with(query: 'CAM-M')
  end

  it 'prioritizes catalog prices in the agent configuration without replacing owner instructions' do
    assistant.update!(response_guidelines: ['Offer alterations on request'], guardrails: ['Never promise next-day delivery'],
                      config: assistant.config.merge('shopify_catalog' => { 'enabled' => true, 'source' => 'live' }))
    instructions = assistant.agent.instructions.call(nil)
    expect(instructions).to include('prioritize its results over prices or stock in FAQs', 'ask which size/color',
                                    'product URL and currency', 'Offer alterations on request', 'Never promise next-day delivery')
    expect(instructions).not_to include('If you are to state something factual')
  end

  it 'preserves the previous FAQ instructions for an assistant without catalog opt-in' do
    instructions = assistant.agent.instructions.call(nil)
    expect(instructions).to include('If you are to state something factual')
    expect(instructions).not_to include('prioritize its results over prices or stock in FAQs', 'ask which size/color')
  end
end
