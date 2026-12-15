require 'rails_helper'

RSpec.describe Reports::PanelCalculations do
  let(:account) { create(:account) }
  let(:amount) do
    create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_model: 'conversation_attribute',
                                         attribute_display_type: 'currency', analytics_unit: 'USD')
  end
  let(:discount) do
    create(:custom_attribute_definition, account: account, attribute_key: 'discount', attribute_model: 'conversation_attribute',
                                         attribute_display_type: 'currency', analytics_unit: 'USD')
  end
  let(:expression) { { 'operator' => 'subtract', 'left' => { 'attribute_id' => amount.id.to_s }, 'right' => { 'attribute_id' => discount.id.to_s } } }
  let(:definition) { { 'id' => 'net', 'name' => 'Neto', 'scope' => 'record', 'expression' => expression } }
  let(:definitions) { [definition] }
  let(:calculator) { described_class.new(account: account, calculations: definitions) }

  it 'calculates each record before aggregation and preserves currency and missing values' do
    expect(calculator.validate).to be_empty
    expect(calculator.type('net')).to eq(entity: 'conversation', unit: 'USD')
    expect(calculator.record_value('net', build(:conversation, custom_attributes: { amount: 100, discount: 15 }))).to eq(85)
    expect(calculator.record_value('net', build(:conversation, custom_attributes: { amount: 100 }))).to be_nil
  end

  it 'rejects a field belonging to another account' do
    foreign = create(:custom_attribute_definition, attribute_display_type: 'number')
    expression['left'] = { 'attribute_id' => foreign.id.to_s }
    expect(calculator.validate).to include(hash_including(code: 'incompatible_type'))
  end

  it 'rejects incompatible currencies' do
    discount.update!(analytics_unit: 'EUR')
    expect(calculator.validate).to include(hash_including(code: 'incompatible_unit'))
  end

  it 'rejects a contact field combined with a conversation field' do
    discount.update!(attribute_model: 'contact_attribute')
    expect(calculator.validate).to include(hash_including(code: 'incompatible_type'))
  end

  it 'rejects indirect cycles' do
    definition['expression']['left'] = { 'ref' => 'other' }
    definitions << definition.deep_dup.merge('id' => 'other', 'expression' => expression.merge('left' => { 'ref' => 'net' }))
    expect(calculator.validate).to include(hash_including(code: 'calculation_cycle'))
  end

  it 'rejects free code, SQL and unknown keys or operators' do
    expression['operator'] = 'eval'
    expression['sql'] = 'SELECT 1'
    expect(calculator.validate).to include(hash_including(code: 'invalid_shape'))
  end

  it 'returns no value when dividing by zero and never returns infinity' do
    expect(described_class.apply('divide', 10, 0)).to be_nil
    expect(described_class.apply('multiply', 1e308, 1e308)).to be_nil
    expect(described_class.apply('divide', 3, 4)).to eq(0.75)
  end

  it 'persists calculations in the existing versioned envelope and retains them on block updates' do
    panel = create(:saved_report_panel, account: account, calculations: definitions)
    loaded = SavedReportPanel.find(panel.id)
    expect(loaded.calculations).to eq(definitions)
    loaded.update!(widgets: loaded.widgets)
    expect(SavedReportPanel.find(panel.id).panel_definition['calculations']).to eq(definitions)
  end

  it 'validates malformed and oversized collections without evaluating them' do
    [nil, {}, 'SELECT 1'].each do |value|
      expect(described_class.new(account: account, calculations: value).validate).to include(hash_including(code: 'invalid_shape'))
    end
    expect(described_class.new(account: account, calculations: [definition] * 31).validate).to include(hash_including(code: 'calculation_limit'))
  end
end
