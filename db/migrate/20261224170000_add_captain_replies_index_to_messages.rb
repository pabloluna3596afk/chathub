class AddCaptainRepliesIndexToMessages < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    # Finds the conversations Captain wrote in without reading the rest of the account's messages.
    add_index :messages, [:account_id, :conversation_id],
              where: "sender_type = 'Captain::Assistant' AND message_type = 1 AND private = false",
              name: 'index_messages_on_captain_replies',
              algorithm: :concurrently,
              if_not_exists: true
  end
end
