require 'rails_helper'

RSpec.describe Captain::CustomTool do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:tool) { create(:captain_custom_tool, account: account, assistant: assistant) }
  let(:value) { 'a "quoted" value' }

  it 'preserves a string in a conditional JSON field' do
    tool.request_template = '{"note":"{% if true %}{{ value }}{% endif %}"}'

    expect(JSON.parse(tool.build_request_body({ value: value }))).to eq('note' => value)
  end

  it 'preserves each string in a JSON list' do
    tool.request_template = '{"items":[{% for item in items %}"{{ item }}"{% unless forloop.last %},{% endunless %}{% endfor %}]}'

    expect(JSON.parse(tool.build_request_body({ items: [value, 'two'] }))).to eq('items' => [value, 'two'])
  end

  it 'preserves an assigned JSON value' do
    tool.request_template = '{% assign saved = value %}{"note":"{{ saved }}"}'

    expect(JSON.parse(tool.build_request_body({ value: value }))).to eq('note' => value)
  end

  it 'keeps parameter text literal' do
    tool.request_template = '{"note":"{{ value }}"}'
    text = '{{ contact.email }} {% assign sample = 7 %}'

    expect(JSON.parse(tool.build_request_body({ value: text }))).to eq('note' => text)
  end

  it 'encodes a conditional address value' do
    tool.endpoint_url = 'https://example.com/items/{% if true %}{{ value }}{% endif %}'

    expect(tool.build_request_url({ value: 'blue shirt' })).to eq('https://example.com/items/blue%20shirt')
  end

  it 'encodes each address value in a loop' do
    tool.endpoint_url = 'https://example.com/items/{% for item in items %}{{ item }}{% unless forloop.last %}/{% endunless %}{% endfor %}'

    expect(tool.build_request_url({ items: ['blue shirt', 'small size'] })).to eq('https://example.com/items/blue%20shirt/small%20size')
  end
end
