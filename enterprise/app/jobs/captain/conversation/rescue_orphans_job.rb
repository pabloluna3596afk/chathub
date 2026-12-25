# Runs when an inbox loses or changes its assistant. deleted_owner_ids are conversations of an assistant that was deleted.
class Captain::Conversation::RescueOrphansJob < ApplicationJob
  # Changing the assistant is disconnecting one and connecting another: give the second step time to happen.
  SWAP_GRACE = 1.minute

  queue_as :medium

  def perform(inbox_id: nil, deleted_owner_ids: [])
    # The join leaves out the conversations of an inbox that is being deleted.
    conversations = ::Conversation.joins(:inbox)
    orphans = Captain::Conversation::OrphanRescue.candidates(conversations.where(inbox_id: inbox_id))
    orphans.find_each { |conversation| rescue_one(conversation) }
    conversations.where(id: deleted_owner_ids).find_each { |conversation| rescue_one(conversation, owner_deleted: true) }
  end

  private

  # One conversation failing never leaves the others mute.
  def rescue_one(conversation, **)
    Captain::Conversation::OrphanRescue.new(conversation, **).perform
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
  end
end
