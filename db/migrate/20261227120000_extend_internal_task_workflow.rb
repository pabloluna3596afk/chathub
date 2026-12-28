class ExtendInternalTaskWorkflow < ActiveRecord::Migration[7.2]
  def up
    add_column :internal_tasks, :blocked_reason, :text
    add_column :internal_tasks, :request_id, :string
    add_column :internal_tasks, :due_notification_at, :datetime
    add_index :internal_tasks, [:account_id, :request_id], unique: true, where: 'request_id IS NOT NULL'
    add_index :internal_tasks, :due_notification_at, where: 'due_notification_at IS NOT NULL'

    # Future commitments are eligible; publishing must not notify historical overdue work.
    execute <<~SQL.squish
      UPDATE internal_tasks SET due_notification_at = due_at
      WHERE due_at > CURRENT_TIMESTAMP AND status IN ('pending', 'in_progress', 'blocked', 'waiting_external')
    SQL
  end

  def down
    remove_index :internal_tasks, :due_notification_at
    remove_index :internal_tasks, [:account_id, :request_id]
    remove_column :internal_tasks, :due_notification_at
    remove_column :internal_tasks, :request_id
    remove_column :internal_tasks, :blocked_reason
  end
end
