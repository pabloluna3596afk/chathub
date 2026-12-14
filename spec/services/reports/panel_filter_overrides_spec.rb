require 'rails_helper'

RSpec.describe Reports::PanelFilterOverrides do
  let(:base) do
    [{ 'attribute_key' => 'inbox_id', 'custom_attribute_type' => '', 'filter_operator' => 'equal_to', 'values' => [1] },
     { 'attribute_key' => 'team_id', 'custom_attribute_type' => '', 'filter_operator' => 'equal_to', 'values' => [2] }]
  end

  it 'replaces only the touched field, including a selection identical to the panel base' do
    overrides = described_class.new([base.first.merge('operation' => 'set', 'values' => [3])]).validate!
    expect(overrides.apply(base)).to eq([base.last, base.first.merge('values' => [3])])
    own = [base.first.merge('values' => [4]), base.last]
    expect(overrides.apply(own)).to eq(overrides.apply(base))
    expect(base.first['values']).to eq([1])
  end

  it 'distinguishes removing a restriction from restoring the saved base' do
    removed = described_class.new([{ attribute_key: 'inbox_id', custom_attribute_type: '', operation: 'remove' }]).validate!
    expect(removed.apply(base)).to eq([base.last])
    expect(described_class.new([]).validate!.apply(base)).to eq(base)
  end

  it 'rejects duplicate fields, unknown operations and malformed values' do
    [[base.first.merge('operation' => 'set')] * 2,
     [base.first.merge('operation' => 'ignore')],
     [base.first.merge('operation' => 'set', 'values' => '3')], nil].each do |invalid|
      expect { described_class.new(invalid).validate! }
        .to(raise_error { |error| expect(error.class.name).to eq('CustomExceptions::InvalidPanelDefinition') })
    end
  end

  it 'leaves effective validation to the same filter contract after replacement or addition' do
    filters = Array.new(10) { |index| { 'attribute_key' => "field_#{index}", 'custom_attribute_type' => '' } }
    replaced = described_class.new([base.first.merge('attribute_key' => 'field_0', 'operation' => 'set')]).validate!.apply(filters)
    added = described_class.new([base.first.merge('operation' => 'set')]).validate!.apply(filters)
    expect(replaced.size).to eq(10)
    errors = []
    validator = Reports::PanelFilterValidator.new(account: build(:account), user: build(:user), errors: errors)
    validator.validate(added, path: 'widgets.0.filters')
    expect(errors).to include(path: 'widgets.0.filters', code: 'filter_limit')
  end
end
