require 'rails_helper'

RSpec.describe Reports::PanelContextExportService do
  it 'exports the same effective context, null samples, timezone and partial totals as the screen' do
    context = { filter_scope: 'custom', date_basis: 'event', timezone: 'America/Guayaquil', since: Time.utc(2026, 12, 10, 5).to_i,
                until: Time.utc(2026, 12, 11, 4, 59, 59).to_i, calculated_at: '2026-12-11T12:00:00Z',
                filters: [{ attribute_key: 'inbox_id', values: [42] }], display_values: { 'conversation:inbox_id' => ['Correo'] },
                overrides: { filters: [{ operation: 'remove', attribute_key: 'team_id' }] }, business_hours: false }
    result = { name: 'Support', timezone: 'America/Guayaquil', widgets: [
      { type: 'metric', metric: 'avg_first_response_time', state: 'empty', value: nil, samples: 0, unit: 'seconds', context: context },
      { type: 'table', columns: ['name'], rows: [{ name: '=1+1' }], total_count: 101, truncated: true, totals_scope: 'shown_rows', context: context }
    ] }
    xml = xlsx_xml(described_class.new(result).to_xlsx)[:all]
    expect(xml).to include('Sin datos', 'Muestras', 'America/Guayaquil', 'Correo', 'shown_rows', 'Se muestran 1 de 101', '2026-12-10T00:00:00-05:00')
    expect(xml).not_to include('<f>')
  end
end
