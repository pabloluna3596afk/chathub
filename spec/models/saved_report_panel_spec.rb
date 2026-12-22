require 'rails_helper'

RSpec.describe SavedReportPanel do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin) }

  %w[metric chart table].each do |type|
    it "rejects #{type} when written directly through the model" do
      panel.widgets.first['type'] = type
      expect(panel).not_to be_valid
      expect(panel.errors.full_messages).to include('widgets.0.type: unsupported_value')
    end
  end

  it 'persists the block envelope and keeps the account empty until a panel is created' do
    expect(account.saved_report_panels).to be_empty
    panel.save!
    expect(panel.reload[:widgets]).to include('__panel_schema' => 2)
    expect(panel.widgets.sole.fetch('type')).to eq('block')
  end

  it 'persists sheets, sharing and dimensions together with formulas on partial updates' do
    panel.sheets = [{ 'id' => 'sales', 'name' => 'Sales' }]
    panel.sharing = { 'mode' => 'account' }
    panel.widgets.first.merge!('sheet_id' => 'sales', 'layout' => { 'width' => 3, 'height' => 2 })
    panel.save!
    loaded = described_class.find(panel.id)
    expect(loaded.sheets).to eq(panel.sheets)
    expect(loaded.sharing).to eq('mode' => 'account')
    loaded.update!(favorite: true)
    loaded.update!(widgets: loaded.widgets.map { |widget| widget.merge('title' => 'Renamed') })
    expect(described_class.find(panel.id).panel_definition).to include('sheets' => panel.sheets, 'sharing' => panel.sharing)
    expect(described_class.find(panel.id).widgets.first['layout']).to eq('width' => 3, 'height' => 2)
  end
end
