require 'rails_helper'

RSpec.describe Reports::PanelBlockRunner do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin, schema_version: 2, timezone: 'America/Guayaquil') }
  let(:start) { Time.utc(2026, 12, 1, 5) }
  let(:finish) { Time.utc(2027, 1, 1, 5) }
  let(:block) do
    { kind: 'bars', data_source: 'conversations', calculation: 'conversations_count', attribute_id: nil,
      operation: nil, group: 'day', color: 'blue', goal: nil, format: 'auto', decimals: 0, auto_title: true }
  end
  let(:widget) { { id: 'block', type: 'block', title: 'Conversations', filter_scope: 'panel', date_basis: 'event', block: block } }
  let(:runner) { described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil') }
  let(:definition) do
    { schema_version: 2, name: 'Operations', timezone: 'America/Guayaquil', date_preset: 'this_month', filters: [], widgets: [widget] }
  end

  it 'groups by local day and excludes the exclusive end' do
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.hour)
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.day)
    create(:conversation, account: account, inbox: inbox, created_at: finish)
    expect(runner.calculate(start, finish)).to include(value: 2, state: 'ready')
    expect(runner.calculate(start, finish)[:points]).to contain_exactly(
      hash_including(label: '2026-12-01', value: 1, samples: 1), hash_including(label: '2026-12-02', value: 1, samples: 1)
    )
  end

  it 'counts writing contacts once across repeated incoming messages and conversations' do
    contact = create(:contact, account: account)
    conversations = create_list(:conversation, 2, account: account, inbox: inbox, contact: contact, created_at: start - 1.year)
    conversations.each do |conversation|
      create_list(:message, 2, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, created_at: start)
    end
    block.merge!(data_source: 'contacts', calculation: 'writing_contacts')
    result = runner.calculate(start, finish)
    expect(result[:value]).to eq(1)
    expect(result[:points].sole[:value]).to eq(1)
  end

  it 'includes cancelled appointments in the denominator and excludes deleted appointments' do
    connection = create(:calendar_connection, account: account)
    %w[confirmed pending_confirmation cancelled].each do |status|
      create(:calendar_event, account: account, calendar_connection: connection, start_at: start, appointment_status: status)
    end
    create(:calendar_event, account: account, calendar_connection: connection, start_at: start, appointment_status: 'confirmed', deleted_at: start)
    block.merge!(data_source: 'appointments', calculation: 'confirmed_percent')
    widget[:date_basis] = 'appointment_start'
    expect(runner.calculate(start, finish)[:value]).to be_within(0.001).of(100.0 / 3)
  end

  it 'sums a fixed currency by agent without turning missing values into zero' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute', attribute_display_type: 'currency',
                                                     attribute_key: 'amount', analytics_unit: 'USD')
    create(:conversation, account: account, inbox: inbox, assignee: admin, created_at: start, custom_attributes: { amount: 125 })
    create(:conversation, account: account, inbox: inbox, assignee: admin, created_at: start, custom_attributes: { amount: 75 })
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'sum', group: 'agent')
    expect(runner.calculate(start, finish)).to include(value: 200, unit: 'USD')
    expect(runner.calculate(start, finish)[:points].sole).to include(label: admin.name, value: 200)
    expect(runner.calculate(finish, finish + 1.day)).to include(value: nil, state: 'empty')
  end

  it 'keeps incomplete drafts and headings persistable' do
    block.merge!(data_source: nil, calculation: nil, group: nil)
    validator = Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin)
    expect(validator.validate).to be_empty
    expect(runner.calculate(start, finish)).to include(state: 'incomplete')
    panel.assign_attributes(definition)
    expect(panel.save).to be(true)
    expect(panel.reload.widgets.sole['block']['data_source']).to be_nil
  end

  it 'filters contact-only appointments through their contact without requiring a conversation' do
    create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute',
                                         attribute_display_type: 'text', attribute_key: 'zone')
    contact = create(:contact, :with_email, account: account, custom_attributes: { zone: 'Centro' })
    connection = create(:calendar_connection, account: account)
    create(:calendar_event, account: account, calendar_connection: connection, contact: contact, conversation: nil, start_at: start)
    panel.filters = [{ attribute_key: 'zone', custom_attribute_type: 'contact_attribute',
                       filter_operator: 'equal_to', values: ['Centro'], query_operator: nil }]
    block.merge!(data_source: 'appointments', calculation: 'appointments_count')
    widget[:date_basis] = 'appointment_start'
    expect(runner.calculate(start, finish)[:value]).to eq(1)
  end

  it 'keeps agents with the same name as separate groups' do
    other = create(:user, account: account, role: :agent, name: admin.name)
    create(:inbox_member, inbox: inbox, user: other)
    [admin, other].each { |user| create(:conversation, account: account, inbox: inbox, assignee: user, created_at: start) }
    block[:group] = 'agent'
    points = runner.calculate(start, finish)[:points]
    expect(points.map { |point| point[:value] }).to eq([1, 1])
    expect(points.map { |point| point[:label] }).to eq([admin.name, admin.name])
    expect(points.pluck(:key).uniq.size).to eq(2)
  end

  it 'uses a compatible custom date for population and day grouping' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                                     attribute_display_type: 'currency', attribute_key: 'amount', analytics_unit: 'USD')
    create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                         attribute_display_type: 'date', attribute_key: 'delivery')
    create(:conversation, account: account, inbox: inbox, created_at: start - 1.year, custom_attributes: { amount: 50, delivery: '2026-12-03' })
    create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 100, delivery: '2027-01-01' })
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'sum')
    widget.merge!(date_basis: 'attribute', date_attribute: 'ca:delivery')
    expect(Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate).to be_empty
    result = runner.calculate(start, finish)
    expect(result[:value]).to eq(50)
    expect(result[:points].sole).to include(label: '2026-12-03', value: 50)
  end

  it 'keeps percentage semantics when the attribute declares a percent unit' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                                     attribute_display_type: 'percent', attribute_key: 'discount', analytics_unit: '%')
    create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { discount: 12.5 })
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'avg')
    expect(runner.calculate(start, finish)).to include(value: 12.5, unit: 'percent')
  end

  it 'allows grouping a checkbox by its true and false values' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                                     attribute_display_type: 'checkbox', attribute_key: 'invoice')
    [false, true].each { |value| create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { invoice: value }) }
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'count', group: "attribute:#{attribute.id}")
    expect(Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate).to be_empty
    expect(runner.calculate(start, finish)[:points].map { |point| point[:label] }).to eq([false, true])
  end

  it 'keeps false checkbox values in the percentage denominator' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                                     attribute_display_type: 'checkbox', attribute_key: 'invoice')
    [true, false, nil].each do |value|
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { invoice: value })
    end
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'checked_percent')
    expect(runner.calculate(start, finish)[:value]).to eq(50)
  end

  it 'recalculates the global percentage rather than averaging the groups' do
    create(:conversation, account: account, inbox: inbox, created_at: start, status: :resolved)
    create_list(:conversation, 3, account: account, inbox: inbox, created_at: start + 1.day, status: :open)
    block[:calculation] = 'resolved_percent'
    result = runner.calculate(start, finish)
    expect(result[:value]).to eq(25)
    expect(result[:points].map { |point| point[:value] }).to eq([100, 0])
  end

  it 'counts each record once per selected list value' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute',
                                                     attribute_display_type: 'list', attribute_key: 'interest')
    create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { interest: %w[Cacao Cacao Chocolate] })
    block[:group] = "attribute:#{attribute.id}"
    expect(runner.calculate(start, finish)[:points].map { |point| point[:value] }).to eq([1, 1])
  end

  it 'rejects malformed block metadata without raising a server error' do
    widget[:block] = 'invalid'
    errors = Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate
    expect(errors).to include(path: 'widgets.0.block', code: 'invalid_shape')
  end

  it 'rejects foreign attributes and unsupported operations at the request boundary' do
    attribute = create(:custom_attribute_definition, attribute_display_type: 'text')
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'sum')
    errors = Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate
    expect(errors).to include(path: 'widgets.0.block', code: 'unavailable_field')
  end

  it 'applies panel changes only to inherited blocks' do
    create(:conversation, account: account, inbox: inbox, created_at: start)
    definition.merge!(date_preset: 'custom', custom_since: start.to_i, custom_until: (finish - 1).to_i)
    definition[:widgets] << widget.deep_dup.merge(id: 'own', filter_scope: 'custom', filters: [], date_preset: 'custom',
                                                  custom_since: start.to_i, custom_until: (finish - 1).to_i)
    definition[:filters] =
      [{ attribute_key: 'status', custom_attribute_type: '', filter_operator: 'equal_to', values: ['resolved'], query_operator: nil }]
    result = Reports::PanelExecutionService.new(definition: definition, panel: panel, account: account, user: admin).perform
    expect(result[:widgets].map { |item| item[:value] }).to eq([0, 1])
  end
end
