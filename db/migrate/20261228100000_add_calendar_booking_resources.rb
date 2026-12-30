class AddCalendarBookingResources < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def migrate(direction)
    previous = connection.select_value('SHOW lock_timeout')
    connection.execute("SET lock_timeout = '5s'")
    super
  ensure
    connection.execute("SET lock_timeout = #{connection.quote(previous)}")
  end

  def change
    add_index :calendar_connection_calendars, [:id, :account_id], unique: true, algorithm: :concurrently
    create_resources
    resource_constraints
    create_services
    service_constraints
    create_memberships
    add_column :calendar_connection_calendars, :weekly_intervals, :jsonb, null: false, default: {}
    add_column :calendar_connection_calendars, :closed_dates, :jsonb, null: false, default: []
    add_event_references
  end

  private

  def create_resources
    create_table :calendar_resources do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :calendar_connection_calendar, null: false, index: { name: 'idx_calendar_resources_calendar' }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :name, null: false
      t.string :phone_number
      t.string :email
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def resource_constraints
    add_index :calendar_resources, [:id, :account_id], unique: true
    add_foreign_key :calendar_resources, :calendar_connection_calendars,
                    column: [:calendar_connection_calendar_id, :account_id], primary_key: [:id, :account_id]
    add_foreign_key :calendar_resources, :account_users, column: [:account_id, :user_id], primary_key: [:account_id, :user_id]
    add_check_constraint :calendar_resources, "kind IN ('team', 'external', 'place')", name: 'calendar_resource_kind'
    add_check_constraint :calendar_resources, "user_id IS NULL OR kind = 'team'", name: 'calendar_resource_user_kind'
  end

  def create_services
    create_table :calendar_services do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.integer :duration_minutes, null: false
      t.integer :buffer_minutes, null: false, default: 0
      t.string :selection_mode, null: false, default: 'customer_choice'
      t.integer :min_notice_minutes, null: false, default: 0
      t.integer :booking_window_days, null: false, default: 60
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def service_constraints
    add_index :calendar_services, [:id, :account_id], unique: true
    add_check_constraint :calendar_services, 'duration_minutes BETWEEN 5 AND 240 AND buffer_minutes BETWEEN 0 AND 240 ' \
                                             'AND min_notice_minutes >= 0 AND booking_window_days BETWEEN 1 AND 365', name: 'calendar_service_limits'
    add_check_constraint :calendar_services, "selection_mode IN ('customer_choice', 'first_available')", name: 'calendar_service_selection'
  end

  def create_memberships
    create_table :calendar_service_resources do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :calendar_service, null: false
      t.references :calendar_resource, null: false
      t.timestamps
    end
    add_index :calendar_service_resources, [:calendar_service_id, :calendar_resource_id], unique: true, name: 'idx_calendar_service_resource_unique'
    [:calendar_service, :calendar_resource].each do |relation|
      add_foreign_key :calendar_service_resources, relation.to_s.pluralize,
                      column: ["#{relation}_id", :account_id], primary_key: [:id, :account_id]
    end
  end

  def add_event_references
    [:calendar_service, :calendar_resource, :calendar_place].each do |relation|
      add_reference :calendar_events, relation, index: false
      table = relation == :calendar_place ? :calendar_resources : relation.to_s.pluralize
      add_foreign_key :calendar_events, table, column: ["#{relation}_id", :account_id], primary_key: [:id, :account_id], validate: false
    end
    add_column :calendar_events, :duration_minutes, :integer
    add_column :calendar_events, :buffer_minutes, :integer
  end
end
