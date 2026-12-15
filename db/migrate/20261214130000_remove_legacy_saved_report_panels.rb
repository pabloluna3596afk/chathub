class RemoveLegacySavedReportPanels < ActiveRecord::Migration[8.0]
  def up
    execute <<~SQL.squish
      DELETE FROM saved_report_panels
      WHERE schema_version <> 2
        OR widgets->'__panel_schema' IS DISTINCT FROM '2'::jsonb
        OR jsonb_typeof(widgets->'items') IS DISTINCT FROM 'array'
        OR EXISTS (
          SELECT 1
          FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(widgets->'items') = 'array' THEN widgets->'items' ELSE '[]'::jsonb END
          ) AS widget
          WHERE widget->>'type' IS DISTINCT FROM 'block'
        )
    SQL

    remove_column :saved_report_panels, :legacy_definition, :jsonb
    change_column_default :saved_report_panels, :schema_version, from: 1, to: 2
    remove_check_constraint :saved_report_panels, name: 'saved_report_panels_supported_version'
    add_check_constraint :saved_report_panels, 'schema_version = 2', name: 'saved_report_panels_supported_version'
  end

  def down
    raise ActiveRecord::IrreversibleMigration, 'Legacy panels were deleted without a backup at the installation owner\'s request'
  end
end
