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
end
