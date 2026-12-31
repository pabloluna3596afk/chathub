class AddCalendarExternalNotices < ActiveRecord::Migration[7.1]
  def up
    add_resource_settings
    create_notices
    add_notice_indexes
  end

  def down
    drop_table :calendar_external_notices
    remove_index :calendar_resources, name: 'idx_calendar_external_recipient'
    remove_foreign_key :calendar_resources, column: :external_inbox_id
    remove_reference :calendar_resources, :external_inbox
    remove_columns :calendar_resources, :external_notices_enabled, :external_paid_templates, :external_daily_agenda, :external_last_incoming_at
    remove_column :calendar_events, :external_notice_revision
  end

  private

  def add_resource_settings
    add_column :calendar_events, :external_notice_revision, :integer, default: 0, null: false
    add_reference :calendar_resources, :external_inbox, foreign_key: { to_table: :inboxes, on_delete: :nullify }
    add_column :calendar_resources, :external_notices_enabled, :boolean, default: false, null: false
    add_column :calendar_resources, :external_paid_templates, :boolean, default: false, null: false
    add_column :calendar_resources, :external_daily_agenda, :boolean, default: false, null: false
    add_column :calendar_resources, :external_last_incoming_at, :datetime
    add_index :calendar_resources, [:external_inbox_id, :phone_number],
              unique: true, where: 'external_notices_enabled = true', name: 'idx_calendar_external_recipient'
  end

  def create_notices
    create_table :calendar_external_notices do |t|
      t.references :calendar_resource, null: false, foreign_key: { on_delete: :cascade }
      t.references :calendar_event, foreign_key: { on_delete: :cascade }
      t.references :inbox, null: false, foreign_key: { on_delete: :cascade }
      t.string :recipient, null: false
      t.string :kind, null: false
      t.string :occurrence_key, null: false
      t.string :reply_token, null: false
      t.jsonb :snapshot, null: false, default: {}
      t.string :status, null: false, default: 'pending'
      t.string :source_id
      t.string :external_error
      t.string :answer
      t.datetime :answered_at
      t.timestamps
    end
  end

  def add_notice_indexes
    add_index :calendar_external_notices, [:calendar_resource_id, :occurrence_key], unique: true, name: 'idx_calendar_external_occurrence'
    add_index :calendar_external_notices, :reply_token, unique: true
    add_index :calendar_external_notices, [:inbox_id, :source_id], unique: true, where: 'source_id IS NOT NULL'
    add_index :calendar_external_notices, [:status, :created_at]
  end
end
