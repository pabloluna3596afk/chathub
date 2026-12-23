require 'rails_helper'

RSpec.describe Reports::PanelDefinitionValidator do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:widget) { build(:saved_report_panel, account: account, created_by: admin).widgets.first.deep_symbolize_keys }
  let(:definition) do
    { schema_version: 2, timezone: 'Etc/UTC', name: 'Support', date_preset: 'last_30_days', filters: [], widgets: [widget] }
  end
  let(:validator) { described_class.new(definition: definition, account: account, user: admin) }

  it 'accepts blocks and omits only the name requirement for a preview' do
    expect(validator.validate!).to eq(definition.deep_stringify_keys)
    definition.delete(:name)
    expect(described_class.new(definition: definition, account: account, user: admin).validate(preview: true)).to be_empty
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'name', code: 'invalid_name')
  end

  [nil, false, [], 'panel'].each do |invalid|
    it "rejects malformed definitions #{invalid.inspect}" do
      expect(described_class.new(definition: invalid, account: account, user: admin).validate)
        .to include(path: 'definition', code: 'invalid_shape')
    end
  end

  %w[metric chart table].each do |type|
    it "rejects the removed #{type} format even inside a v2 definition" do
      widget[:type] = type
      expect(validator.validate).to include(path: 'widgets.0.type', code: 'unsupported_value')
    end
  end

  it 'rejects sheets and sheet identities on all newly written definitions' do
    definition[:sheets] = [{ id: 'main', name: 'Main' }]
    widget[:sheet_id] = 'main'
    expect(validator.validate).to include(path: 'definition', code: 'unknown_key')
    expect(validator.validate).to include(path: 'widgets.0', code: 'unknown_key')
  end

  it 'rejects old widget properties on a block' do
    widget[:metric] = 'conversations_count'
    expect(validator.validate).to include(path: 'widgets.0', code: 'unknown_key')
  end

  it 'rejects v1 and noninteger versions' do
    [1, 2.0, '2'].each do |version|
      definition[:schema_version] = version
      expect(described_class.new(definition: definition, account: account, user: admin).validate)
        .to include(path: 'schema_version', code: 'unsupported_version')
    end
  end

  it 'accepts a thousand blocks and rejects the next block and duplicate identifiers' do
    definition[:widgets] = Array.new(1000) { |index| widget.merge(id: "w#{index}") }
    expect(validator.validate).to be_empty
    definition[:widgets] << widget.merge(id: 'above-limit')
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'widgets', code: 'widget_limit')
    definition[:widgets] = [widget, widget]
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'widgets.1.id', code: 'duplicate_id')
  end

  it 'requires a complete own range' do
    widget.merge!(filter_scope: 'custom', filters: [])
    expect(validator.validate).to include(path: 'widgets.0.date_preset', code: 'invalid_value')
    widget[:date_preset] = 'last_7_days'
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to be_empty
  end

  it 'rejects inactive conditions and ranges on inherited blocks' do
    widget.merge!(filters: [], date_preset: 'last_7_days')
    expect(validator.validate).to include(path: 'widgets.0.filters', code: 'inactive_filters')
  end

  it 'keeps the 366 day inclusive limit in the chosen zone' do
    definition.merge!(timezone: 'America/Guayaquil', date_preset: 'custom',
                      custom_since: Time.utc(2024, 1, 1, 5).to_i, custom_until: Time.utc(2025, 1, 1, 4, 59, 59).to_i)
    expect(validator.validate).to be_empty
    definition[:custom_until] += 1
    expect(described_class.new(definition: definition, account: account, user: admin).validate).to include(path: 'custom_until', code: 'range_limit')
  end

  it 'rejects invalid zones and unrepresentable timestamps at the boundary' do
    definition.merge!(timezone: 'Never/Here', date_preset: 'custom', custom_since: 10**100, custom_until: (10**100) + 1)
    expect(validator.validate).to include(path: 'timezone', code: 'invalid_timezone')
    expect(validator.errors).to include(path: 'custom_since', code: 'invalid_range')
  end

  it 'enforces the account quota while permitting previews' do
    create_list(:saved_report_panel, SavedReportPanel::MAX_PER_ACCOUNT, account: account, created_by: admin)
    expect(validator.validate(creating: true)).to include(path: 'widgets', code: 'panel_limit')
    expect(validator.validate(preview: true)).to be_empty
  end
end
