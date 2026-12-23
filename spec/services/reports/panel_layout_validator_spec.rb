require 'rails_helper'

RSpec.describe Reports::PanelLayoutValidator do
  subject(:validate) do
    described_class.new(definition: definition, account: account, errors: errors).validate
    errors
  end

  let(:account) { create(:account) }
  let(:widget) { { 'id' => 'one', 'block' => { 'kind' => 'number' } } }
  let(:definition) { { 'widgets' => [widget] } }
  let(:errors) { [] }

  it 'supports flat definitions without layout metadata' do
    expect(validate).to be_empty
  end

  it 'accepts explicit dimensions in the four-column grid' do
    widget['layout'] = { 'width' => 3, 'height' => 2 }
    expect(validate).to be_empty
  end

  [[5, 2], [1, 0], [1.5, 2], [1, 7], ['2', 2]].each do |width, height|
    it "rejects dimensions #{width.inspect} by #{height}" do
      widget['layout'] = { 'width' => width, 'height' => height }
      expect(validate).to include(path: 'widgets.0.layout', code: 'invalid_value')
    end
  end

  it 'enforces the minimum size for chart content' do
    widget['block']['kind'] = 'bars'
    widget['layout'] = { 'width' => 1, 'height' => 2 }
    expect(validate).to include(path: 'widgets.0.layout', code: 'invalid_value')
  end

  it 'allows a compact two-row list' do
    widget['block']['kind'] = 'table'
    widget['layout'] = { 'width' => 2, 'height' => 2 }
    expect(validate).to be_empty
  end

  it 'rejects a one-row list' do
    widget['block']['kind'] = 'table'
    widget['layout'] = { 'width' => 2, 'height' => 1 }
    expect(validate).to include(path: 'widgets.0.layout', code: 'invalid_value')
  end

  it 'rejects malformed sharing data' do
    definition['sharing'] = { 'mode' => 'agents', 'agent_ids' => 'all' }
    expect(validate).to include(path: 'sharing.agent_ids', code: 'invalid_value')
  end
end
