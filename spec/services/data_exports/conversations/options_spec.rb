require 'rails_helper'

RSpec.describe DataExports::Conversations::Options do
  let(:account) { create(:account) }
  let(:base) { { data_type: 'conversations', columns: %w[display_id contact_document_number], export_format: 'xlsx' } }

  it 'preserves the fork’s identity fields and permits an XLSX transcript archive without requiring reports' do
    account.disable_features!('reports', 'report_export')
    options = described_class.new(account: account, options: base.merge(include_message_history: true)).validate!
    expect(options.stored_options).to include(
      'schema_version' => 1, 'columns' => %w[display_id contact_document_number],
      'export_format' => 'xlsx', 'include_message_history' => true
    )
  end

  it 'rejects unknown, duplicate or incorrectly typed columns and settings' do
    [
      { data_type: 'other' }, { columns: 'display_id' }, { columns: %w[display_id destroy!] }, { columns: %w[display_id display_id] },
      { columns: ['contact_name'] }, { columns: ['display_id', 1] }, { include_message_history: 'true' }, { export_format: 'zip' }, { unknown: true }
    ].each do |invalid|
      expect { described_class.new(account: account, options: base.merge(invalid)).validate! }.to raise_error(DataExports::InvalidOptions)
    end
  end

  it 'validates account-scoped identifiers and rejects malformed filter values' do
    foreign_inbox = create(:inbox)
    [
      { 'inbox_ids' => [foreign_inbox.id] }, { 'inbox_ids' => ['1'] }, { 'statuses' => ['unknown'] },
      { 'statuses' => [] }, { 'priorities' => ['unknown'] }, { 'unknown' => [1] }
    ].each do |filters|
      expect { described_class.new(account: account, options: base.merge(filters: filters)).validate! }.to raise_error(DataExports::InvalidOptions)
    end
  end

  it 'accepts UTC half-open date bounds and rejects reversed or invalid ranges' do
    range = { 'gte' => '2026-01-01T00:00:00Z', 'lt' => '2026-02-01T00:00:00Z' }
    options = described_class.new(account: account, options: base.merge(filters: { created_at: range })).validate!
    expect(options.filters['created_at']).to eq(range)
    [range.merge('lt' => range['gte']), range.merge('gte' => 'not a date'), range.merge('extra' => '2026-01-01T00:00:00Z')].each do |bounds|
      expect do
        described_class.new(account: account, options: base.merge(filters: { created_at: bounds })).validate!
      end.to raise_error(DataExports::InvalidOptions)
    end
  end

  it 'accepts one advanced filter mode and rejects ambiguous modes or malformed payloads' do
    payload = [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['open'], query_operator: nil }]
    expect(described_class.new(account: account, options: base.merge(payload: payload)).validate!.payload.size).to eq(1)
    [
      { payload: payload, filters: { statuses: ['open'] } }, { payload: 'invalid' },
      { payload: [{ attribute_key: 'status', filter_operator: 'equal_to', values: 'open' }] },
      { list_filters: { assignee_type: 'unknown' } }, { list_filters: { inbox_id: create(:inbox).id } }
    ].each do |invalid|
      expect { described_class.new(account: account, options: base.merge(invalid)).validate! }.to raise_error(DataExports::InvalidOptions)
    end
  end
end
