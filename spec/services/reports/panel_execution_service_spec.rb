require 'rails_helper'

RSpec.describe Reports::PanelExecutionService do
  let(:account) { create(:account, reporting_timezone: 'UTC') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin) }
  let(:inbox_a) { create(:inbox, account: account) }
  let(:inbox_b) { create(:inbox, account: account) }
  let(:condition) { { 'attribute_key' => 'inbox_id', 'custom_attribute_type' => '', 'filter_operator' => 'equal_to', 'values' => [inbox_a.id] } }
  let(:widget) do
    { 'id' => 'panel', 'type' => 'metric', 'metric' => 'conversations_count', 'filter_scope' => 'panel', 'date_basis' => 'conversation_created' }
  end
  let(:definition) do
    { 'schema_version' => 2, 'name' => 'Support', 'timezone' => 'UTC', 'date_preset' => 'last_7_days', 'filters' => [condition],
      'widgets' => [widget, widget.merge('id' => 'own', 'filter_scope' => 'custom', 'filters' => [condition.merge('values' => [inbox_b.id])],
                                         'date_preset' => 'last_30_days')] }
  end

  it 'resolves own bases independently and replaces only the selected temporal field, including Todos and reset' do
    create(:conversation, account: account, inbox: inbox_a)
    2.times { create(:conversation, account: account, inbox: inbox_b) }
    original = definition.deep_dup
    base = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform
    expect(base[:widgets].pluck(:value)).to eq([1, 2])
    overrides = { filters: [condition.merge('operation' => 'set', 'values' => [inbox_b.id])] }
    changed = described_class.new(definition: definition, panel: panel, account: account, user: admin, overrides: overrides).perform
    expect(changed[:widgets].pluck(:value)).to eq([2, 2])
    expect(changed[:widgets].last[:context][:date_preset]).to eq('last_30_days')
    removed = { filters: [{ operation: 'remove', attribute_key: 'inbox_id', custom_attribute_type: '' }] }
    all = described_class.new(definition: definition, panel: panel, account: account, user: admin, overrides: removed).perform
    expect(all[:widgets].pluck(:value)).to eq([3, 3])
    expect(described_class.new(definition: definition, panel: panel, account: account, user: admin).perform[:widgets].pluck(:value)).to eq([1, 2])
    expect(definition).to eq(original)
  end

  it 'localizes incompatible overrides without retaining the old value or stopping compatible cards' do
    definition['filters'] = []
    definition['widgets'] = [widget, widget.merge('id' => 'contacts', 'metric' => 'contacts_count', 'date_basis' => 'contact_created')]
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin,
                                 overrides: { filters: [condition.merge('operation' => 'set')] }).perform
    expect(result[:widgets].first).to include(state: 'ready', value: 0)
    expect(result[:widgets].last).to include(state: 'error', value: nil, error: 'invalid_configuration')
  end

  it 'rejects another account selection as an unavailable resource on each card' do
    foreign = create(:inbox)
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin,
                                 overrides: { filters: [condition.merge('operation' => 'set', 'values' => [foreign.id])] }).perform
    expect(result[:widgets].map { |card| card[:state] }).to eq(%w[error error])
  end

  it 'isolates SQL failures in savepoints and does not expose exception text' do
    calls = 0
    allow(Reports::PanelWidgetRunner).to receive(:new).and_wrap_original do |original, **args|
      runner = original.call(**args)
      allow(runner).to receive(:calculate) do
        calls += 1
        ActiveRecord::Base.connection.execute('SELECT 1/0') if calls == 1
        { value: 8 }
      end
      runner
    end
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform
    expect(result[:widgets].first).to include(error: 'calculation_failed', value: nil)
    expect(result[:widgets].last).to include(value: 8, state: 'ready')
  end

  it 'uses a single reference instant and replaces the whole range on every card' do
    travel_to Time.utc(2026, 12, 11, 12) do
      result = described_class.new(definition: definition, panel: panel, account: account, user: admin,
                                   overrides: { range: { date_preset: 'yesterday' } }).perform
      expect(result[:widgets].map { |card| card[:context][:since] }.uniq).to eq([Time.utc(2026, 12, 10).to_i])
      expect(result[:widgets].map { |card| card[:context][:date_basis] }.uniq).to eq(['conversation_created'])
    end
  end

  it 'records queries, allocations and elapsed time for twelve independently filtered cards' do
    require 'objspace'
    definition['widgets'] = Array.new(12) do |index|
      inbox = create(:inbox, account: account)
      create(:conversation, account: account, inbox: inbox)
      widget.merge('id' => "card_#{index}", 'filter_scope' => 'custom', 'date_preset' => 'last_7_days',
                   'filters' => [condition.merge('values' => [inbox.id])])
    end
    queries = 0
    before_memory = ObjectSpace.memsize_of_all
    before_allocations = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = nil
    ActiveSupport::Notifications.subscribed(->(*) { queries += 1 }, 'sql.active_record') do
      result = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform
    end
    Rails.logger.info "Panel12: queries=#{queries}, allocations=#{GC.stat(:total_allocated_objects) - before_allocations}, " \
                      "ruby_bytes_delta=#{ObjectSpace.memsize_of_all - before_memory}, " \
                      "seconds=#{Process.clock_gettime(Process::CLOCK_MONOTONIC) - started}"
    expect(result[:widgets].pluck(:value)).to eq(Array.new(12, 1))
  end
end
