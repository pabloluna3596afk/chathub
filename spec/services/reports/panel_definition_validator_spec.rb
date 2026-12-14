require 'rails_helper'

RSpec.describe Reports::PanelDefinitionValidator do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:widget) do
    { id: 'count', type: 'metric', source: 'preset', metric: 'conversations_count', filter_scope: 'panel', date_basis: 'conversation_created' }
  end
  let(:definition) do
    { schema_version: 2, timezone: 'Etc/UTC', name: 'Support', date_preset: 'last_30_days', filters: [], widgets: [widget] }
  end
  let(:validator) { described_class.new(definition: definition, account: account, user: admin) }

  it 'accepts a valid definition without requiring results' do
    expect(validator.validate!).to eq(definition.deep_stringify_keys)
  end

  it 'omits only the required name and new panel quota for preview' do
    definition.delete(:name)
    expect(validator.validate(preview: true)).to be_empty
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'name', code: 'invalid_name')
  end

  [nil, false, [], 'panel'].each do |invalid|
    it "rejects malformed definitions #{invalid.inspect}" do
      errors = described_class.new(definition: invalid, account: account, user: admin).validate
      expect(errors).to include(path: 'definition', code: 'invalid_shape')
    end
  end

  [nil, {}, false, ['not a widget']].each do |invalid|
    it "rejects malformed widget arrays #{invalid.inspect}" do
      definition[:widgets] = invalid
      expect { validator.validate! }.to(raise_error { |error| expect(error.class.name).to eq('CustomExceptions::InvalidPanelDefinition') })
    end
  end

  it 'rejects unknown keys, unknown versions and malformed scalar values with field paths' do
    definition.merge!(schema_version: 3, favorite: 'true', unexpected: 1)
    errors = validator.validate
    expect(errors).to include(path: 'schema_version', code: 'unsupported_version')
    expect(errors).to include(path: 'favorite', code: 'invalid_value')
    expect(errors).to include(path: 'definition', code: 'unknown_key')
  end

  it 'requires an integer version rather than accepting an equal floating point number' do
    definition[:schema_version] = 2.0
    expect(validator.validate).to include(path: 'schema_version', code: 'unsupported_version')
  end

  it 'reports unrepresentable timestamps as invalid input instead of raising from the timezone library' do
    definition.merge!(date_preset: 'custom', custom_since: 10**100, custom_until: (10**100) + 1)
    expect(validator.validate).not_to be_empty
  end

  it 'accepts twelve widgets and rejects thirteen and duplicate identifiers' do
    definition[:widgets] = Array.new(12) { |index| widget.merge(id: "w#{index}") }
    expect(validator.validate).to be_empty
    definition[:widgets] << widget.merge(id: 'thirteenth')
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'widgets', code: 'widget_limit')
    definition[:widgets] = [widget, widget]
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'widgets.1.id', code: 'duplicate_id')
  end

  %w[unique_contacts_count contacts_count].each do |metric|
    it "rejects unimplemented chart series for #{metric}" do
      widget.merge!(type: 'chart', metric: metric, date_basis: metric == 'contacts_count' ? 'contact_created' : 'conversation_created')
      expect(validator.validate).to include(path: 'widgets.0.type', code: 'unsupported_visualization')
    end
  end

  it 'rejects pie, line and invalid granularity before selecting a runner route' do
    widget.merge!(type: 'chart', chart_kind: 'pie', group_by: 'impossible')
    expect(validator.validate).to include(path: 'widgets.0.chart_kind', code: 'unsupported_visualization')
    expect(validator.errors).to include(path: 'widgets.0.group_by', code: 'invalid_granularity')
    widget[:chart_kind] = 'line'
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.chart_kind', code: 'unsupported_visualization')
  end

  it 'rejects event date on a record measure and creation date of conversation on new contacts' do
    widget[:date_basis] = 'event'
    expect(validator.validate).to include(path: 'widgets.0.date_basis', code: 'incompatible_date')
    widget.merge!(metric: 'contacts_count', date_basis: 'conversation_created')
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.date_basis', code: 'incompatible_date')
  end

  it 'requires a complete own range and does not merge panel filters into it' do
    inbox = create(:inbox, account: account)
    definition[:filters] = [{ attribute_key: 'inbox_id', custom_attribute_type: '', filter_operator: 'equal_to', values: [inbox.id] }]
    widget.merge!(metric: 'contacts_count', date_basis: 'contact_created', filter_scope: 'custom', filters: [])
    expect(validator.validate).to include(path: 'widgets.0.date_preset', code: 'invalid_value')
    widget[:date_preset] = 'last_7_days'
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to be_empty
  end

  it 'rejects conversation filters for new contacts and legacy widget scopes' do
    widget.merge!(metric: 'contacts_count', date_basis: 'contact_created', scope_type: 'agent', scope_id: admin.id)
    inbox = create(:inbox, account: account)
    definition[:filters] = [{ attribute_key: 'inbox_id', custom_attribute_type: '', filter_operator: 'equal_to', values: [inbox.id] }]
    expect(validator.validate).to include(path: 'widgets.0.filters.0', code: 'incompatible_filter')
    expect(validator.errors).to include(path: 'widgets.0.scope_type', code: 'legacy_scope')
  end

  it 'revalidates custom attribute existence, entity and type at each validation' do
    attribute = create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_display_type: 'number')
    widget.merge!(source: 'aggregation', aggregation_entity: 'conversations', aggregation_op: 'sum', aggregation_field: 'ca:amount')
    expect(validator.validate).to be_empty
    attribute.update!(attribute_display_type: 'text')
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.aggregation_field', code: 'unavailable_field')
    attribute.destroy!
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.aggregation_field', code: 'unavailable_field')
  end

  it 'rejects unknown dates and custom date axes with the wrong entity or type' do
    widget.merge!(date_attribute: 'ca:missing', date_basis: 'attribute')
    expect(validator.validate).to include(path: 'widgets.0.date_attribute', code: 'unavailable_field')
    create(:custom_attribute_definition, account: account, attribute_key: 'missing',
                                         attribute_model: 'contact_attribute', attribute_display_type: 'date')
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.date_attribute', code: 'unavailable_field')
  end

  it 'keeps the 366 day inclusive limit in the chosen IANA zone' do
    definition.merge!(timezone: 'America/Guayaquil', date_preset: 'custom',
                      custom_since: Time.utc(2024, 1, 1, 5).to_i, custom_until: Time.utc(2025, 1, 1, 4, 59, 59).to_i)
    expect(validator.validate).to be_empty
    definition[:custom_until] += 1
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'custom_until', code: 'range_limit')
  end

  it 'rejects invalid zones, partial ranges and reversed ranges' do
    definition.merge!(timezone: 'Never/Here', date_preset: 'custom', custom_since: 20)
    expect(validator.validate).to include(path: 'timezone', code: 'invalid_timezone')
    expect(validator.errors).to include(path: 'custom_since', code: 'invalid_range')
    definition.merge!(timezone: 'UTC', custom_until: 10)
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'custom_until', code: 'reversed_range')
  end

  it 'accepts the fiftieth panel, rejects the fifty-first and keeps preview available' do
    create_list(:saved_report_panel, 49, account: account, created_by: admin)
    expect(validator.validate(creating: true)).to be_empty
    create(:saved_report_panel, account: account, created_by: admin)
    expect(validator.validate(creating: true)).to include(path: 'widgets', code: 'panel_limit')
    expect(validator.validate(preview: true)).to be_empty
  end

  it 'validates custom columns and dimensions of detail and pivot tables against the account' do
    create(:custom_attribute_definition, attribute_key: 'amount')
    widget.merge!(type: 'table', table_kind: 'conversations', columns: ['ca:amount'])
    expect(validator.validate).to include(path: 'widgets.0.columns.ca:amount', code: 'unavailable_field')
    widget.merge!(table_kind: 'pivot', columns: %w[name conversations_count], pivot: { row_attribute: 'ca:missing' })
    expect(described_class.new(definition: definition, account: account, user: admin).validate)
      .to include(path: 'widgets.0.pivot.row_attribute', code: 'unavailable_field')
  end
end
