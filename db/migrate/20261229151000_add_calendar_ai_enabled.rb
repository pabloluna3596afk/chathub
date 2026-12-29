class AddCalendarAiEnabled < ActiveRecord::Migration[7.2]
  def change
    add_column :calendar_connection_calendars, :ai_enabled, :boolean, null: false, default: true
  end
end
