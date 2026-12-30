class Conversations::UserMentionJob < ApplicationJob
  queue_as :default

  def perform(mentioned_user_ids, conversation_id, account_id)
    conversation = Account.find(account_id).conversations.find(conversation_id)
    mentioned_user_ids.each do |mentioned_user_id|
      user = conversation.account.users.find_by(id: mentioned_user_id)
      next unless user && Notification.recipient_authorized?(conversation: conversation, user: user)

      mention = Mention.find_or_initialize_by(
        user_id: mentioned_user_id,
        conversation_id: conversation_id,
        account_id: account_id
      )

      mention.update!(mentioned_at: Time.zone.now)
    end
  end
end
