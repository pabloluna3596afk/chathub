class CreateCalendarBookingHolds < ActiveRecord::Migration[7.1]
  def migrate(direction)
    previous = connection.select_value('SHOW lock_timeout')
    connection.execute("SET lock_timeout = '5s'")
    super
  ensure
    connection.execute("SET lock_timeout = #{connection.quote(previous)}")
  end

  def change
    create_table :calendar_booking_holds do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :calendar_connection, null: false
      t.references :actor, polymorphic: true
      t.string :external_calendar_id, null: false
      t.string :google_event_id, null: false
      t.text :calendar_ids, array: true, null: false
      t.string :idempotency_key
      t.datetime :start_at, null: false
      t.datetime :end_at, null: false
      t.datetime :expires_at, null: false
      t.string :state, null: false, default: 'pending'
      t.datetime :abandoned_at
      t.integer :retry_count, null: false, default: 0
      t.jsonb :data, null: false
      t.timestamps
    end
    add_hold_indexes
    add_hold_foreign_key
  end

  private

  def add_hold_foreign_key
    add_foreign_key :calendar_booking_holds, :calendar_connections,
                    column: [:calendar_connection_id, :account_id], primary_key: [:id, :account_id]
  end

  def add_hold_indexes
    add_index :calendar_booking_holds, :expires_at
    add_index :calendar_booking_holds, [:account_id, :idempotency_key], unique: true, where: 'idempotency_key IS NOT NULL'
    columns = [:calendar_connection_id, :external_calendar_id, :google_event_id]
    add_index :calendar_booking_holds, columns, unique: true, name: 'index_calendar_booking_holds_remote_identity'
  end
end
