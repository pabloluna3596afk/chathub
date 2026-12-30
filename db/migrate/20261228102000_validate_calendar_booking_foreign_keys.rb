class ValidateCalendarBookingForeignKeys < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def migrate(direction)
    previous = connection.select_value('SHOW lock_timeout')
    previous_statement = connection.select_value('SHOW statement_timeout')
    connection.execute("SET lock_timeout = '5s'")
    connection.execute("SET statement_timeout = '0'")
    super
  ensure
    connection.execute("SET lock_timeout = #{connection.quote(previous)}")
    connection.execute("SET statement_timeout = #{connection.quote(previous_statement)}")
  end

  def up
    [:calendar_service_id, :calendar_resource_id, :calendar_place_id].each do |column|
      validate_foreign_key :calendar_events, column: [column, :account_id]
    end
  end

  def down; end
end
