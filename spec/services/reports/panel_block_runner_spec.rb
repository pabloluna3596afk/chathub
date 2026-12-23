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

  def points_with_records(result)
    result[:points].select { |point| point[:samples].positive? }
  end

  it 'returns absolute differences from a zero baseline and dense hourly mini-series without extra queries' do
    block.merge!(kind: 'number', group: nil)
    create(:conversation, account: account, inbox: inbox, created_at: start + 3.hours)
    result = runner.calculate(start, start + 1.day)
    expect(result).to include(value: 1, previous_value: 0, difference: 1, trend: nil)
    expect(result[:series].length).to eq(24)
    expect(result[:series].sum { |point| point[:value] }).to eq(1)
    expect(result[:series][3]).to include(value: 1)
    expect(result[:series].first[:date]).to end_with('-05:00')
  end

  it 'compares whole local days across daylight-saving changes' do
    block.merge!(kind: 'number', group: nil)
    zone = ActiveSupport::TimeZone['America/New_York']
    beginning = zone.local(2026, 3, 8)
    ending = zone.local(2026, 3, 9)
    create(:conversation, account: account, inbox: inbox, created_at: zone.local(2026, 3, 7, 0, 30))
    local_runner = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: zone.name)
    expect(local_runner.calculate(beginning, ending)).to include(value: 0, previous_value: 1, difference: -1)
  end

  it 'keeps previous and current metric operands in separate cache entries' do
    panel.calculations = [{ 'id' => 'total', 'name' => 'Total', 'scope' => 'metric',
                            'expression' => { 'operator' => 'multiply', 'left' => { 'metric' => 'conversations_count' },
                                              'right' => { 'value' => 2 } } }]
    block.merge!(kind: 'number', group: nil, data_source: 'calculated', calculation: 'total')
    create_list(:conversation, 2, account: account, inbox: inbox, created_at: start + 3.hours)
    create(:conversation, account: account, inbox: inbox, created_at: start - 3.hours)
    expect(runner.calculate(start, start + 1.day)).to include(value: 4, previous_value: 2, difference: 2)
  end

  context 'with saved calculations' do
    let(:amount) do
      create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_model: 'conversation_attribute',
                                           attribute_display_type: 'number')
    end
    let(:discount) do
      create(:custom_attribute_definition, account: account, attribute_key: 'discount', attribute_model: 'conversation_attribute',
                                           attribute_display_type: 'number')
    end
    let(:net) do
      { 'id' => 'net', 'name' => 'Neto', 'scope' => 'record',
        'expression' => { 'operator' => 'subtract', 'left' => { 'attribute_id' => amount.id.to_s },
                          'right' => { 'attribute_id' => discount.id.to_s } } }
    end

    it 'sums per-record net values and skips missing attributes' do
      panel.calculations = [net]
      block.merge!(data_source: 'calculated', calculation: 'net', operation: 'sum')
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 100, discount: 15 })
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 50, discount: 5 })
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 200 })
      expect(runner.calculate(start, finish)).to include(value: 130, state: 'ready', unit: 'number')
      expect(points_with_records(runner.calculate(start, finish)).sole).to include(value: 130)
    end

    it 'calculates a global ratio from the original totals rather than group averages' do
      panel.calculations = [{ 'id' => 'ratio', 'name' => 'Resueltas / total', 'scope' => 'metric',
                              'expression' => { 'operator' => 'divide', 'left' => { 'metric' => 'resolved_count' },
                                                'right' => { 'metric' => 'conversations_count' } } }]
      block.merge!(data_source: 'calculated', calculation: 'ratio', operation: nil)
      create(:conversation, account: account, inbox: inbox, created_at: start, status: :resolved)
      create_list(:conversation, 3, account: account, inbox: inbox, created_at: start + 1.day, status: :open)
      expect(runner.calculate(start, finish)).to include(value: 0.25, state: 'ready')
      expect(points_with_records(runner.calculate(start, finish)).pluck(:value)).to eq([1.0, 0.0])
      expect(runner.calculate(finish, finish + 1.day)).to include(value: nil, state: 'no_base')
    end

    it 'keeps saved calculation identifiers separate from built-in measurement identifiers' do
      panel.calculations = [net.merge('id' => 'resolved_percent')]
      block.merge!(data_source: 'calculated', calculation: 'resolved_percent', operation: 'sum')
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 100, discount: 10 })
      expect(runner.calculate(start, finish)).to include(value: 90, state: 'ready', unit: 'number')
    end

    it 'uses saved record aggregates as metric operands and excludes other accounts' do
      panel.calculations = [net, { 'id' => 'average', 'name' => 'Neto por conversación', 'scope' => 'metric',
                                   'expression' => { 'operator' => 'divide',
                                                     'left' => { 'aggregate' => { 'ref' => 'net', 'operation' => 'sum' } },
                                                     'right' => { 'metric' => 'conversations_count' } } }]
      block.merge!(data_source: 'calculated', calculation: 'average', operation: nil)
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 100, discount: 10 })
      create(:conversation, created_at: start, custom_attributes: { amount: 9999, discount: 0 })
      expect(runner.calculate(start, finish)).to include(value: 90.0, state: 'ready')
    end

    it 'uses the appointment date for saved appointment ratios even when created earlier' do
      panel.calculations = [{ 'id' => 'ratio', 'name' => 'Confirmadas / total', 'scope' => 'metric',
                              'expression' => { 'operator' => 'divide', 'left' => { 'metric' => 'confirmed_count' },
                                                'right' => { 'metric' => 'appointments_count' } } }]
      block.merge!(data_source: 'calculated', calculation: 'ratio', operation: nil)
      widget[:date_basis] = 'appointment_start'
      connection = create(:calendar_connection, account: account)
      %w[confirmed cancelled].each do |status|
        create(:calendar_event, account: account, calendar_connection: connection, start_at: start,
                                created_at: start - 1.year, appointment_status: status)
      end
      expect(runner.calculate(start, finish)).to include(value: 0.5, state: 'ready')
      validator = Reports::PanelDefinitionValidator.new(definition: definition.merge(calculations: panel.calculations), account: account, user: admin)
      expect(validator.validate).to be_empty
    end
  end

  it 'groups by local day and excludes the exclusive end' do
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.hour)
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.day)
    create(:conversation, account: account, inbox: inbox, created_at: finish)
    expect(runner.calculate(start, finish)).to include(value: 2, state: 'ready')
    expect(points_with_records(runner.calculate(start, finish))).to contain_exactly(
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
    expect(points_with_records(result).sole[:value]).to eq(1)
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

  it 'filters multiple inboxes and keeps same-named inboxes as distinct groups' do
    other = create(:inbox, account: account, name: inbox.name)
    excluded = create(:inbox, account: account)
    create(:conversation, account: account, inbox: inbox, created_at: start)
    create(:conversation, account: account, inbox: other, created_at: start)
    create(:conversation, account: account, inbox: other, created_at: start)
    create(:conversation, account: account, inbox: excluded, created_at: start)
    panel.filters = [{ attribute_key: 'inbox_id', custom_attribute_type: '', filter_operator: 'equal_to',
                       values: [inbox.id, other.id], query_operator: nil }]
    block[:group] = 'inbox'
    definition[:filters] = panel.filters
    expect(Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate).to be_empty
    result = runner.calculate(start, finish)
    expect(result[:value]).to eq(3)
    expect(result[:points].pluck(:value).sort).to eq([1, 2])
    expect(result[:points].pluck(:label).uniq).to eq([inbox.name])
    expect(result[:points].pluck(:key).uniq.size).to eq(2)
  end

  it 'shows one aggregate point when a chart is not separated' do
    create(:conversation, account: account, inbox: inbox, created_at: start)
    block[:group] = 'none'
    expect(runner.calculate(start, finish)[:points].map(&:symbolize_keys)).to eq([{ key: 'none', label: nil, value: 1, samples: 1 }])
  end

  it 'does not offer inbox attribution for contact records' do
    block.merge!(data_source: 'contacts', calculation: 'contacts_count', group: 'inbox')
    expect(Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate)
      .to include(include(code: 'unavailable_field'))
  end

  it 'rejects inbox attribution when a metric formula depends on contacts' do
    calculation = { 'id' => 'contact-ratio', 'name' => 'Contact ratio', 'scope' => 'metric',
                    'expression' => { 'operator' => 'divide', 'left' => { 'metric' => 'conversations_count' },
                                      'right' => { 'metric' => 'contacts_count' } } }
    block.merge!(data_source: 'calculated', calculation: 'contact-ratio', operation: nil, group: 'inbox')
    definition[:calculations] = [calculation]
    expect(Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin).validate)
      .to include(include(code: 'unavailable_field'))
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
    expect(points_with_records(result).sole).to include(label: '2026-12-03', value: 50)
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
    expect(points_with_records(result).pluck(:value)).to eq([100, 0])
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

  it 'keeps every day of the mini-series after a day without midnight' do
    block.merge!(kind: 'number', group: nil)
    zone = ActiveSupport::TimeZone['America/Santiago']
    create(:conversation, account: account, inbox: inbox, created_at: zone.local(2026, 9, 8, 12))
    local_runner = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: zone.name)
    result = local_runner.calculate(zone.local(2026, 9, 4), zone.local(2026, 9, 10))
    expect(result[:series].pluck(:value)).to eq([0, 0, 0, 0, 1, 0])
  end

  it 'compares a day without midnight with the whole previous day' do
    block.merge!(kind: 'number', group: nil)
    zone = ActiveSupport::TimeZone['America/Santiago']
    create(:conversation, account: account, inbox: inbox, created_at: zone.local(2026, 9, 5, 0, 30))
    local_runner = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: zone.name)
    expect(local_runner.calculate(zone.local(2026, 9, 6), zone.local(2026, 9, 7))).to include(value: 0, previous_value: 1)
  end

  it 'measures the previous period in the database with the same result as the records' do
    block.merge!(kind: 'number', group: nil)
    contact = create(:contact, account: account, created_at: start - 1.hour)
    conversations = create_list(:conversation, 3, account: account, inbox: inbox, contact: contact, created_at: start - 1.hour)
    conversations.each do |conversation|
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, created_at: start - 1.hour)
    end
    # An incoming message reopens the conversation, so the status is set last.
    conversations.first(2).each { |conversation| conversation.reload.update!(status: :resolved) }
    expected = { 'conversations' => { 'conversations_count' => 3, 'resolved_count' => 2, 'resolved_percent' => 200.0 / 3 },
                 'contacts' => { 'contacts_count' => 1, 'writing_contacts' => 1 },
                 'messages' => { 'incoming_messages_count' => 3, 'outgoing_messages_count' => 0 },
                 'appointments' => { 'appointments_count' => 0, 'confirmed_percent' => nil } }
    expected.each do |source, calculations|
      calculations.each do |calculation, value|
        block.merge!(data_source: source, calculation: calculation)
        result = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil')
                                .calculate(start, start + 1.day)
        expect(result[:previous_value]).to eq(value), "#{calculation}: #{result[:previous_value].inspect}"
      end
    end
  end

  it 'stops before loading more records than one card may hold' do
    stub_const("#{described_class}::MAX_RECORDS", 1)
    create_list(:conversation, 2, account: account, inbox: inbox, created_at: start + 1.hour)
    expect { runner.calculate(start, finish) }.to raise_error(described_class::RecordLimitExceeded)
  end

  context 'with dates that have no records' do
    let(:values) do
      lambda do |finish_at|
        described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil')
                       .calculate(start, finish_at)[:points].map { |point| [point[:label], point[:value]] }
      end
    end

    before { travel_to(start + 3.days + 1.hour) }

    it 'draws them as zero up to today, without inventing the future' do
      block[:kind] = 'line'
      create(:conversation, account: account, inbox: inbox, created_at: start + 1.day)
      expect(values.call(finish)).to eq([['2026-12-01', 0], ['2026-12-02', 1], ['2026-12-03', 0], ['2026-12-04', 0]])
      expect(values.call(start + 2.days)).to eq([['2026-12-01', 0], ['2026-12-02', 1]])
    end

    it 'reaches later records and groups weeks from their first day' do
      block.merge!(kind: 'line', group: 'week')
      create(:conversation, account: account, inbox: inbox, created_at: start + 14.days)
      expect(values.call(finish)).to eq([['2026-11-30', 0], ['2026-12-07', 0], ['2026-12-14', 1]])
    end

    it 'leaves percentages and averages without a value, but sums as zero' do
      create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_model: 'conversation_attribute',
                                           attribute_display_type: 'number')
      create(:conversation, account: account, inbox: inbox, created_at: start, custom_attributes: { amount: 10 })
      two_days = start + 2.days
      block[:calculation] = 'resolved_percent'
      expect(values.call(two_days)).to eq([['2026-12-01', 0], ['2026-12-02', nil]])
      attribute = { data_source: 'attributes', calculation: nil, attribute_id: account.custom_attribute_definitions.sole.id.to_s }
      block.merge!(attribute, operation: 'avg')
      expect(values.call(two_days)).to eq([['2026-12-01', 10], ['2026-12-02', nil]])
      block[:operation] = 'sum'
      expect(values.call(two_days)).to eq([['2026-12-01', 10], ['2026-12-02', 0]])
    end

    it 'does not add empty dates to lists' do
      block[:kind] = 'table'
      create(:conversation, account: account, inbox: inbox, created_at: start + 1.day)
      expect(values.call(finish)).to eq([['2026-12-02', 1]])
    end
  end

  it 'ends the mini-series now, or at a later record, instead of dropping to zero' do
    block.merge!(kind: 'number', group: nil)
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.hour)
    series = lambda do |finish_at|
      described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil')
                     .calculate(start, finish_at)[:series].pluck(:value)
    end
    travel_to(start + 2.hours + 30.minutes) { expect(series.call(start + 1.day)).to eq([0, 1, 0]) }
    travel_to(start + 2.days + 1.hour) do
      expect(series.call(finish)).to eq([1, 0, 0])
      create(:conversation, account: account, inbox: inbox, created_at: start + 3.days)
      expect(series.call(finish)).to eq([1, 0, 0, 1])
    end
  end

  it 'counts a Twilio number that carries WhatsApp as WhatsApp' do
    block.merge!(kind: 'table', group: 'channel')
    whatsapp = create(:channel_twilio_sms, :whatsapp, account: account)
    sms = create(:channel_twilio_sms, account: account)
    [whatsapp, sms].each { |channel| create(:conversation, account: account, inbox: channel.inbox, created_at: start) }
    expect(runner.calculate(start, finish)[:points].pluck(:label)).to contain_exactly('Channel::Whatsapp', 'Channel::TwilioSms')
  end
end
