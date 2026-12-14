require 'rails_helper'

RSpec.describe Reports::PanelWidgetValidator do
  let(:evidence) { JSON.parse(Rails.root.join('spec/fixtures/reports/panels_phase1.json').read) }
  let(:account) { build(:account, reporting_timezone: evidence.fetch('timezone')) }

  it 'retains all seventeen requests with a fixed UTC observation window' do
    expect(evidence.fetch('cases').keys).to match_array((1..17).map { |index| format('P%02d', index) })
    expect(Time.at(evidence.fetch('since')).utc).to eq(Time.utc(2026, 11, 12))
    expect(Time.at(evidence.fetch('until')).utc).to eq(Time.utc(2026, 12, 11, 23, 59, 59))
  end

  it 'preserves the excessive range rejection from P12' do
    definition = evidence.dig('cases', 'P12', 'request', 'saved_report_panel')
    expect do
      Reports::PanelDateRange.validate(definition.fetch('custom_since'), definition.fetch('custom_until'), account: account)
    end.to(raise_error { |error| expect(error.class.name).to eq('CustomExceptions::InvalidReportDateRange') })
  end

  %w[P14 P16].each do |case_id|
    it "preserves the invalid metric or sort rejection from #{case_id}" do
      panel = SavedReportPanel.new(evidence.dig('cases', case_id, 'request', 'saved_report_panel'))
      expect { panel.validate_widget_configuration! }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end
end
