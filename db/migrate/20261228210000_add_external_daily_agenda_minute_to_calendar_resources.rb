class AddExternalDailyAgendaMinuteToCalendarResources < ActiveRecord::Migration[7.1]
  def change
    add_column :calendar_resources, :external_daily_agenda_minute, :integer, default: 420, null: false
  end
end
