# Captain::SilenceWatchdogJob looks every minute for the conversations Captain is handling, oldest first.
class AddCaptainWaitingIndexToConversations < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    add_index :conversations, :last_activity_at,
              where: "status = 2 AND assignee_id IS NULL AND ai_assignee_type = 'Captain::Assistant'",
              name: 'index_conversations_attended_by_captain', algorithm: :concurrently, if_not_exists: true
  end
end
