require 'rails_helper'

RSpec.describe Reports::PanelExecutionService do
  let(:account) { create(:account, reporting_timezone: 'UTC') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin) }
  let(:inbox_a) { create(:inbox, account: account) }
  let(:inbox_b) { create(:inbox, account: account) }
  let(:condition) { { 'attribute_key' => 'inbox_id', 'custom_attribute_type' => '', 'filter_operator' => 'equal_to', 'values' => [inbox_a.id] } }
  let(:widget) do
    build(:saved_report_panel, account: account, created_by: admin).widgets.first.merge('id' => 'panel')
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
    definition['widgets'] = [widget, widget.deep_dup.merge('id' => 'invalid', 'date_basis' => 'conversation_created')]
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin,
                                 overrides: { filters: [condition.merge('operation' => 'set')] }).perform
    expect(result[:widgets].first).to include(state: 'empty', value: 0)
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
    allow(Reports::PanelBlockRunner).to receive(:new).and_wrap_original do |original, **args|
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
      expect(result[:widgets].map { |card| card[:context][:date_basis] }.uniq).to eq(['event'])
    end
  end

  it 'uses persisted sharing instead of trusting the supplied definition' do
    panel.save!
    agent = create(:user, account: account, role: :agent)
    forged = definition.merge('sharing' => { 'mode' => 'account' })
    expect do
      described_class.new(definition: forged, panel: panel, account: account, user: agent).perform
    end.to raise_error(Pundit::NotAuthorizedError)
  end

  it 'keeps remaining recipients able to read after another recipient leaves the account' do
    agent = create(:user, account: account, role: :agent)
    removed = create(:user, account: account, role: :agent)
    panel.sharing = { 'mode' => 'agents', 'agent_ids' => [agent.id, removed.id] }
    panel.save!
    account.account_users.find_by!(user_id: removed.id).destroy!
    result = described_class.new(definition: panel.panel_definition, panel: panel, account: account, user: agent).perform
    expect(result[:widgets].first[:state]).not_to eq('error')
  end

  it 'keeps shared conversation and appointment metrics within the readers visibility' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: inbox_a, user: agent)
    visible = create(:conversation, account: account, inbox: inbox_a)
    hidden = create(:conversation, account: account, inbox: inbox_b)
    connection = create(:calendar_connection, account: account)
    [visible, hidden].each do |conversation|
      create(:calendar_event, account: account, calendar_connection: connection, conversation: conversation,
                              start_at: 1.hour.ago, end_at: 30.minutes.ago)
    end
    panel.sharing = { 'mode' => 'account' }
    panel.save!
    definition['filters'] = []
    appointment = widget.deep_dup.merge('id' => 'appointments', 'date_basis' => 'appointment_start')
    appointment['block'].merge!('data_source' => 'appointments', 'calculation' => 'appointments_count')
    definition['widgets'] = [widget, appointment]
    result = described_class.new(definition: definition, panel: panel, account: account, user: agent).perform
    expect(result[:widgets].pluck(:value)).to eq([1, 1])
  end

  it 'rechecks revocation between block queries without returning partial results' do
    panel.sharing = { 'mode' => 'account' }
    panel.save!
    agent = create(:user, account: account, role: :agent)
    service = described_class.new(definition: definition, panel: panel, account: account, user: agent)
    allow(service).to receive(:execute).and_wrap_original do |original, *args|
      result = original.call(*args)
      SavedReportPanel.find(panel.id).update!(sharing: { 'mode' => 'admins' })
      result
    end
    expect { service.perform }.to raise_error(Pundit::NotAuthorizedError)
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

  it 'answers no access when a reader is outside one of the filtered inboxes' do
    inbox_b.update!(name: 'Hidden sales')
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: inbox_a, user: agent)
    create(:conversation, account: account, inbox: inbox_a)
    create(:conversation, account: account, inbox: inbox_b)
    panel.sharing = { 'mode' => 'account' }
    panel.save!
    result = described_class.new(definition: definition, panel: panel, account: account, user: agent).perform
    expect(result[:widgets].first).to include(state: 'ready', value: 1)
    expect(result[:widgets].last).to include(state: 'error', error: 'permission_denied', value: nil)
    expect(result.to_json).not_to include('Hidden sales')
  end

  it 'reports a period with too many records without affecting the other cards' do
    stub_const('Reports::PanelBlockRunner::MAX_RECORDS', 1)
    create(:conversation, account: account, inbox: inbox_a)
    create_list(:conversation, 2, account: account, inbox: inbox_b)
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform
    expect(result[:widgets].first).to include(value: 1)
    expect(result[:widgets].last).to include(state: 'error', error: 'too_many_records')
  end
end
