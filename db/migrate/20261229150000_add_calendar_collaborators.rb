class AddCalendarCollaborators < ActiveRecord::Migration[7.2]
  def change
    add_column :calendar_connection_calendars, :all_team_access, :boolean, null: false, default: true
    create_table :calendar_members do |t|
      t.references :account, null: false, foreign_key: true
      t.references :calendar_connection_calendar, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :calendar_members, [:calendar_connection_calendar_id, :user_id], unique: true, name: 'index_calendar_members_on_calendar_and_user'
  end
end
