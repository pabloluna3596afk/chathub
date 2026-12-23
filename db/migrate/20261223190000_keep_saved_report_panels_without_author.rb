class KeepSavedReportPanelsWithoutAuthor < ActiveRecord::Migration[8.0]
  def up
    change_column_null :saved_report_panels, :created_by_id, true
    remove_foreign_key :saved_report_panels, column: :created_by_id
    add_foreign_key :saved_report_panels, :users, column: :created_by_id, on_delete: :nullify
  end

  # The column was mandatory, so panels without an author go to the first administrator of their account.
  def down
    execute <<~SQL.squish
      UPDATE saved_report_panels
      SET created_by_id = (
        SELECT account_users.user_id FROM account_users
        INNER JOIN users ON users.id = account_users.user_id
        WHERE account_users.account_id = saved_report_panels.account_id
        ORDER BY account_users.role DESC, account_users.id
        LIMIT 1
      )
      WHERE created_by_id IS NULL
    SQL
    if select_value('SELECT COUNT(*) FROM saved_report_panels WHERE created_by_id IS NULL').to_i.positive?
      raise ActiveRecord::IrreversibleMigration, 'Some panels belong to accounts without users: assign them an author before going back'
    end

    remove_foreign_key :saved_report_panels, column: :created_by_id
    add_foreign_key :saved_report_panels, :users, column: :created_by_id
    change_column_null :saved_report_panels, :created_by_id, false
  end
end
