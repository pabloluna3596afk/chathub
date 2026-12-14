class VersionSavedReportPanels < ActiveRecord::Migration[8.0]
  def up
    add_column :saved_report_panels, :schema_version, :integer, default: 1, null: false
    add_column :saved_report_panels, :timezone, :string
    add_column :saved_report_panels, :legacy_definition, :jsonb
    add_column :saved_report_panels, :lock_version, :integer, default: 0, null: false
    add_check_constraint :saved_report_panels, 'schema_version IN (1, 2)', name: 'saved_report_panels_supported_version'
  end

  def down
    if select_value('SELECT COUNT(*) FROM saved_report_panels WHERE schema_version = 2').to_i.positive?
      raise ActiveRecord::IrreversibleMigration, 'Keep the v2 reader or explicitly restore converted definitions before removing version columns'
    end

    remove_check_constraint :saved_report_panels, name: 'saved_report_panels_supported_version'
    remove_column :saved_report_panels, :lock_version
    remove_column :saved_report_panels, :legacy_definition
    remove_column :saved_report_panels, :timezone
    remove_column :saved_report_panels, :schema_version
  end
end
