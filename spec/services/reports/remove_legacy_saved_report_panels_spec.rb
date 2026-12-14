require 'rails_helper'
require Rails.root.join('db/migrate/20261214130000_remove_legacy_saved_report_panels')

RSpec.describe RemoveLegacySavedReportPanels do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin) }
  let(:connection) { ActiveRecord::Base.connection }

  before do
    connection.add_column :saved_report_panels, :legacy_definition, :jsonb
    connection.change_column_default :saved_report_panels, :schema_version, 1
    connection.remove_check_constraint :saved_report_panels, name: 'saved_report_panels_supported_version'
    connection.add_check_constraint :saved_report_panels, 'schema_version IN (1, 2)', name: 'saved_report_panels_supported_version'
  end

  it 'removes v1, v2 legacy and mixed panels while preserving all seven block kinds and account data' do
    panel
    Reports::PanelBlockCatalog::KINDS.each do |kind|
      item = panel.widgets.first.deep_dup
      item['block']['kind'] = kind
      item['block']['group'] = 'day' unless %w[number meter text].include?(kind)
      create(:saved_report_panel, account: account, created_by: admin, widgets: [item])
    end
    kept = SavedReportPanel.order(:id).pluck(:id, :widgets, :name, :filters, :created_by_id)
    base = panel.attributes.except('id')
    %w[metric chart table].each do |type|
      old = { 'id' => 'old', 'type' => type, 'metric' => 'conversations_count' }
      SavedReportPanel.insert_all!([ # rubocop:disable Rails/SkipsModelValidations
                                     base.merge('schema_version' => 1, 'widgets' => [old]),
                                     base.merge('widgets' => { '__panel_schema' => 2, 'items' => [old] }),
                                     base.merge('widgets' => { '__panel_schema' => 2, 'items' => [panel.widgets.first, old] })
                                   ])
    end
    expect(SavedReportPanel.count).to eq(kept.size + 9)

    described_class.new.up

    expect(SavedReportPanel.order(:id).pluck(:id, :widgets, :name, :filters, :created_by_id)).to eq(kept)
    expect(connection.column_exists?(:saved_report_panels, :legacy_definition)).to be(false)
    expect(connection.columns(:saved_report_panels).find { |column| column.name == 'schema_version' }.default).to eq('2')
    expect(Account.exists?(account.id)).to be(true)
    expect(User.exists?(admin.id)).to be(true)
  end

  it 'refuses to pretend that deleted definitions can be restored' do
    expect { described_class.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
  end
end
