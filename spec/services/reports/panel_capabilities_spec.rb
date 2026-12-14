require 'rails_helper'

RSpec.describe Reports::PanelCapabilities do
  let(:account) { create(:account) }
  let(:catalog) { described_class.new(account: account).perform }

  it 'covers every existing preset and restricts unique contacts to a number' do
    expect(catalog[:metrics].keys).to match_array(SavedReportPanel::ALLOWED_METRICS)
    expect(catalog[:metrics]['unique_contacts_count']).to include(
      population: 'conversations', distinct: 'contact_id', visualizations: ['metric']
    )
    expect(catalog[:metrics]['contacts_count']).to include(population: 'contacts', filter_entities: ['contact'])
    expect(catalog[:chart_kinds]).to eq(['bar'])
    expect(catalog[:granularities]).to eq(%w[day week month])
  end

  it 'distinguishes event dates from conversation cohorts without changing formulas' do
    expect(catalog[:metrics]['avg_first_response_time']).to include(
      event: 'first_response', unit: 'seconds', date_bases: %w[event conversation_created], default_date_basis: 'event'
    )
    expect(catalog[:metrics]['conversations_count'][:date_bases]).to eq(['conversation_created'])
  end

  it 'only exposes attributes of the authorized account with their current types' do
    create(:custom_attribute_definition, account: account, attribute_key: 'revenue', attribute_display_type: 'number')
    create(:custom_attribute_definition, attribute_key: 'foreign')
    expect(catalog[:attributes]).to contain_exactly(
      include(key: 'revenue', type: 'number', operations: %w[count sum avg min max], date_axis: false)
    )
  end
end
