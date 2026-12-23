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

  it 'flattens every legacy sheet in sheet order and rewrites the envelope without sheet metadata' do
    panel.save!
    first = panel.widgets.first
    raw = panel[:widgets].merge('sheets' => [{ 'id' => 'main', 'name' => 'Overview' }, { 'id' => 'sales', 'name' => 'Sales' }],
                                'sharing' => { 'mode' => 'account' },
                                'items' => [first.merge('id' => 'sales-card', 'sheet_id' => 'sales'),
                                            first.merge('id' => 'main-card', 'sheet_id' => 'main', 'layout' => { 'width' => 1, 'height' => 1 })])
    # Persist the retired envelope before exercising migration through the new validator.
    panel.update_column(:widgets, raw) # rubocop:disable Rails/SkipsModelValidations
    loaded = described_class.find(panel.id)
    expect(loaded.widgets.pluck('id')).to eq(%w[main-card sales-card])
    expect(loaded.widgets.first['layout']).to eq('width' => 1, 'height' => 2)
    expect(loaded.widgets.pluck('sheet_id')).to all(be_nil)
    loaded.update!(favorite: true)
    expect(loaded.reload[:widgets]).not_to have_key('sheets')
    expect(loaded.sharing).to eq('mode' => 'account')
    expect(loaded.widgets.pluck('id')).to eq(%w[main-card sales-card])
  end

  it 'preserves sharing and dimensions through partial updates' do
    panel.sharing = { 'mode' => 'account' }
    panel.widgets.first['layout'] = { 'width' => 3, 'height' => 2 }
    panel.save!
    loaded = described_class.find(panel.id)
    loaded.update!(favorite: true)
    loaded.update!(widgets: loaded.widgets.map { |widget| widget.merge('title' => 'Renamed') })
    expect(loaded.reload.panel_definition).to include('sharing' => { 'mode' => 'account' })
    expect(loaded.widgets.first['layout']).to eq('width' => 3, 'height' => 2)
    expect(loaded.panel_definition).not_to have_key('sheets')
  end

  it 'stays editable after its author loses the administrator role or leaves the account' do
    inbox = create(:inbox, account: account)
    panel.filters = [{ 'attribute_key' => 'inbox_id', 'custom_attribute_type' => '', 'filter_operator' => 'equal_to', 'values' => [inbox.id] }]
    panel.save!
    account.account_users.find_by!(user_id: admin.id).update!(role: :agent)
    expect(described_class.find(panel.id).update(name: 'Demoted author')).to be(true)
    account.account_users.find_by!(user_id: admin.id).destroy!
    expect(described_class.find(panel.id).update(name: 'Author left')).to be(true)
  end

  it 'keeps the panel, without author, when the user record of its author is deleted' do
    panel.save!
    admin.destroy!
    loaded = described_class.find(panel.id)
    expect(loaded.created_by_id).to be_nil
    expect(loaded.update(name: 'Still editable')).to be(true)
  end

  it 'requires an author when it is created' do
    expect(build(:saved_report_panel, account: account, created_by: nil)).not_to be_valid
  end
end
