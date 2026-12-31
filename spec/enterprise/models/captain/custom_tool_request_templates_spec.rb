require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod
RSpec.describe Captain::CustomTool, 'request templates' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }

  def tool_with(url: 'https://example.com/orders', body: nil)
    record = create(:captain_custom_tool, account: account, assistant: assistant, http_method: 'POST', request_template: body)
    record.update_column(:endpoint_url, url) # rubocop:disable Rails/SkipsModelValidations
    record
  end

  def body_of(template, params)
    JSON.parse(tool_with(body: template).build_request_body(params))
  end

  describe 'body values' do
    it 'passes a JSON list or object placed outside quotes as JSON' do
      body = body_of('{"items": {{ items }}, "qty": {{ qty }}}', items: '[{"sku":"A"}]', qty: '2')

      expect(body).to eq('items' => [{ 'sku' => 'A' }], 'qty' => 2)
    end

    it 'passes booleans, null and numbers outside quotes as JSON' do
      body = body_of('{"a": {{ a }}, "b": {{ b }}, "c": {{ c }}}', a: 'true', b: 'null', c: '3.5')

      expect(body).to eq('a' => true, 'b' => nil, 'c' => 3.5)
    end

    it 'accepts Ruby lists and hashes outside quotes' do
      body = body_of('{"items": {{ items }}, "meta": {{ meta }}}', items: [1, 2], meta: { 'k' => 'v' })

      expect(body).to eq('items' => [1, 2], 'meta' => { 'k' => 'v' })
    end

    it 'inserts text that is not JSON outside quotes as one complete string' do
      body = body_of('{"qty": {{ qty }}}', qty: '1, "admin": true')

      expect(body).to eq('qty' => '1, "admin": true')
    end

    it 'keeps a value that is a JSON string as that string' do
      expect(body_of('{"note": {{ note }}}', note: '"hello"')).to eq('note' => 'hello')
    end

    it 'escapes values inside quotes, also with an escaped quote or a condition around them' do
      template = '{"a": "say \"{{ a }}\"", "b": "{% if true %}{{ b }}{% endif %}"}'
      body = body_of(template, a: 'x"y', b: 'p"q')

      expect(body).to eq('a' => 'say "x"y"', 'b' => 'p"q')
    end

    it 'treats text before and after as the template wrote it' do
      expect(body_of('{"order_id": "{{ order_id }}"}', order_id: 'A-1')).to eq('order_id' => 'A-1')
    end

    it 'keeps every value escaped as text when the quotes of the template cannot be followed' do
      body = tool_with(body: '{"a": "{% if true %}"{% endif %}{{ a }}"}').build_request_body({ a: 'x"y' })

      expect(body).to include('x\"y')
    end

    it 'keeps the current result for an empty value outside quotes' do
      tool = tool_with(body: '{"a": {{ a }}}')

      expect { tool.build_request_body({ a: '' }) }.to raise_error(Variables::DeliveryRenderer::Error)
    end
  end

  describe 'address host' do
    def url_of(url, params) = tool_with(url: url).build_request_url(params)

    it 'accepts a host name with a port in the domain part' do
      expect(url_of('https://{{ shop }}.example.com/orders', shop: 'my-shop')).to eq('https://my-shop.example.com/orders')
      expect(url_of('https://{{ host }}:8443/x/{{ id }}', host: 'api.example.com', id: 'a b')).to eq('https://api.example.com:8443/x/a%20b')
    end

    it 'refuses a domain value that carries more than a host name' do
      tool = tool_with(url: 'https://{{ shop }}.example.com/orders')

      expect { tool.build_request_url({ shop: 'x.evil.com/' }) }.to raise_error(Variables::DeliveryRenderer::Error)
      expect { tool.build_request_url({ shop: 'a@b' }) }.to raise_error(Variables::DeliveryRenderer::Error)
    end

    it 'keeps an address that starts with a variable as it was' do
      expect(url_of('{{ base }}/orders/{{ id }}', base: 'https://example.com/v1', id: '7')).to eq('https://example.com/v1/orders/7')
    end

    it 'does not touch a literal address' do
      expect(url_of('https://example.com/orders', {})).to eq('https://example.com/orders')
    end
  end
end
# rubocop:enable RSpec/DescribeMethod
