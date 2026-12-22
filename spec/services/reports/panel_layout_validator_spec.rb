require 'rails_helper'

RSpec.describe Reports::PanelLayoutValidator do
  let(:account) { create(:account) }
  let(:definition) { { 'widgets' => [{ 'id' => 'one' }] } }
  let(:errors) { [] }

  def validate
    described_class.new(definition: definition, account: account, errors: errors).validate
    errors
  end

  it 'supports legacy definitions without layout metadata' do
    expect(validate).to be_empty
  end

  it 'accepts multiple sheets with an explicit block size' do
    definition['sheets'] = [{ 'id' => 'main', 'name' => 'Support' }, { 'id' => 'sales', 'name' => 'Sales' }]
    definition['widgets'].first.merge!('sheet_id' => 'sales', 'layout' => { 'width' => 3, 'height' => 2 })
    expect(validate).to be_empty
  end

  it 'rejects duplicate sheets, orphaned blocks and invalid dimensions' do
    definition['sheets'] = [{ 'id' => 'other', 'name' => 'Support' }, { 'id' => 'other', 'name' => 'Duplicate' }]
    definition['widgets'].first['layout'] = { 'width' => 5, 'height' => 0 }
    expect(validate.pluck(:code)).to contain_exactly('duplicate_id', 'unavailable_field', 'invalid_value')
  end

  it 'rejects empty sheets and malformed sharing data' do
    definition.merge!('sheets' => [], 'sharing' => { 'mode' => 'agents', 'agent_ids' => 'all' })
    expect(validate).to include(path: 'sheets', code: 'invalid_shape')
    expect(errors).to include(path: 'sharing.agent_ids', code: 'invalid_value')
  end
end
