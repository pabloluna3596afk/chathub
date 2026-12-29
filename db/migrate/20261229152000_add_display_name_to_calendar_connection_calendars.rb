class AddDisplayNameToCalendarConnectionCalendars < ActiveRecord::Migration[7.2]
  def change
    add_column :calendar_connection_calendars, :display_name, :string
  end
end
