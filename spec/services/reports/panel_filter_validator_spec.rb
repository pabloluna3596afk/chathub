require 'rails_helper'

RSpec.describe Reports::PanelFilterValidator do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:errors) { [] }
  let(:validator) { described_class.new(account: account, user: admin, errors: errors) }
  let(:condition) { { attribute_key: 'status', custom_attribute_type: '', filter_operator: 'equal_to', values: ['open'] } }

  it 'requires arrays of conditions and does not coerce malformed values' do
    validator.validate([condition.merge(values: 'open')], path: 'filters')
    expect(errors).to include(path: 'filters.0.values', code: 'invalid_shape')
    validator.validate({}, path: 'filters')
    expect(errors).to include(path: 'filters', code: 'invalid_shape')
  end

  it 'rejects repeated canonical fields and OR expressions without flattening them' do
    validator.validate([condition, condition.merge(query_operator: 'OR')], path: 'filters')
    expect(errors).to include(path: 'filters.1', code: 'duplicate_field')
    expect(errors).to include(path: 'filters.1.query_operator', code: 'invalid_operator')
  end

  it 'keeps equally named contact and conversation attributes distinct' do
    %w[conversation_attribute contact_attribute].each do |entity|
      create(:custom_attribute_definition, account: account, attribute_key: 'rating', attribute_model: entity, attribute_display_type: 'number')
    end
    filters = %w[conversation_attribute contact_attribute].map do |entity|
      condition.merge(attribute_key: 'rating', custom_attribute_type: entity, values: [10])
    end
    validator.validate(filters, path: 'filters')
    expect(errors).to be_empty
  end

  it 'accepts ten distinct conditions and rejects eleven' do
    filters = Array.new(11) do |index|
      create(:custom_attribute_definition, account: account, attribute_key: "score_#{index}", attribute_display_type: 'number')
      condition.merge(attribute_key: "score_#{index}", custom_attribute_type: 'conversation_attribute', values: [index])
    end
    validator.validate(filters.take(10), path: 'filters')
    expect(errors).to be_empty
    validator.validate(filters, path: 'filters')
    expect(errors).to include(path: 'filters', code: 'filter_limit')
  end

  it 'does not reveal whether an inbox is nonexistent or belongs to another account' do
    foreign_inbox = create(:inbox)
    [foreign_inbox.id, foreign_inbox.id + 100_000].each do |id|
      validator.validate([condition.merge(attribute_key: 'inbox_id', values: [id])], path: 'filters')
    end
    expect(errors).to eq(Array.new(2) { { path: 'filters.0.values', code: 'unavailable_selection' } })
  end

  it 'rejects string identifiers and stale enum values' do
    inbox = create(:inbox, account: account)
    validator.validate([condition.merge(attribute_key: 'inbox_id', values: [inbox.id.to_s])], path: 'filters')
    validator.validate([condition.merge(values: ['deleted_status'])], path: 'filters')
    expect(errors).to eq(Array.new(2) { { path: 'filters.0.values', code: 'invalid_value' } })
  end

  it 'enforces numeric operations and current custom attribute options' do
    create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_display_type: 'number')
    validator.validate([condition.merge(attribute_key: 'amount', custom_attribute_type: 'conversation_attribute',
                                        filter_operator: 'contains', values: [10])], path: 'filters')
    expect(errors).to include(path: 'filters.0.filter_operator', code: 'invalid_operator')
  end

  it 'requires empty values for presence and one value for ordering' do
    create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_display_type: 'number')
    filter = condition.merge(attribute_key: 'amount', custom_attribute_type: 'conversation_attribute', filter_operator: 'is_present')
    validator.validate([filter], path: 'filters')
    expect(errors).to include(path: 'filters.0.values', code: 'invalid_value')
    errors.clear
    validator.validate([filter.merge(values: [])], path: 'filters')
    expect(errors).to be_empty
  end

  it 'rejects automation-only fields instead of treating them as report filters' do
    validator.validate([condition.merge(attribute_key: 'within_business_hours', values: [true])], path: 'filters')
    expect(errors).to include(path: 'filters.0.attribute_key', code: 'unavailable_field')
  end
end
