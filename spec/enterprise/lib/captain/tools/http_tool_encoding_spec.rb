require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::Tools::HttpTool, 'encoding of values in the request' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:tool_context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:sent) { [] }

  before do
    allow(SafeFetch).to receive(:fetch) do |url, **options, &block|
      sent << { url: url, body: options[:body] }
      block.call(Struct.new(:tempfile).new(StringIO.new('ok')))
    end
  end

  def run_tool(url:, args:, method: 'GET', request_template: nil, schema: nil)
    schema ||= args.keys.map { |name| { 'name' => name.to_s, 'type' => 'string', 'description' => name.to_s } }
    record = create(:captain_custom_tool, account: account, assistant: assistant, http_method: method, response_template: nil,
                                          endpoint_url: url, request_template: request_template, param_schema: schema)
    record.tool(assistant).perform(tool_context, **args)
  end

  it 'encodes a value placed in the query' do
    run_tool(url: 'https://example.com/orders?id={{ id }}', args: { id: '1&x=2' })

    expect(sent.first[:url]).to eq('https://example.com/orders?id=1%26x%3D2')
  end

  it 'encodes a value placed in the path' do
    run_tool(url: 'https://example.com/customers/{{ id }}/orders', args: { id: '../other' })

    expect(sent.first[:url]).to eq('https://example.com/customers/..%2Fother/orders')
  end

  it 'keeps accents and spaces valid' do
    run_tool(url: 'https://example.com/search?q={{ q }}', args: { q: 'camisa azul señora' })

    expect(sent.first[:url]).to eq('https://example.com/search?q=camisa%20azul%20se%C3%B1ora')
  end

  it 'does not encode twice a value the template already encodes' do
    run_tool(url: 'https://example.com/search?q={{ q | url_encode }}', args: { q: 'a b&c' })

    expect(sent.first[:url]).to eq('https://example.com/search?q=a+b%26c')
  end

  it 'leaves the fixed part of the address untouched' do
    run_tool(url: 'https://example.com/v1/orders/list?status=open&id={{ id }}', args: { id: '7' })

    expect(sent.first[:url]).to eq('https://example.com/v1/orders/list?status=open&id=7')
  end

  it 'keeps a host or a whole address that comes from a variable' do
    run_tool(url: 'https://{{ host }}/orders/{{ id }}', args: { host: 'example.com', id: 'a b' }, schema: [
               { 'name' => 'host', 'type' => 'string', 'description' => 'h' }, { 'name' => 'id', 'type' => 'string', 'description' => 'i' }
             ])

    expect(sent.first[:url]).to eq('https://example.com/orders/a%20b')
  end

  it 'does not let a lone dot segment walk up the path' do
    run_tool(url: 'https://example.com/customers/{{ id }}', args: { id: '..' })

    expect(sent.first[:url]).to eq('https://example.com/customers/%2E%2E')
  end

  it 'keeps typed values inside the JSON body' do
    run_tool(url: 'https://example.com/orders', method: 'POST', request_template: '{"note": "{{ note }}", "qty": 2}',
             args: { note: 'say "hi"\nthen "x": "y", "admin": true' })

    expect(JSON.parse(sent.first[:body])).to eq('note' => 'say "hi"\nthen "x": "y", "admin": true', 'qty' => 2)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
