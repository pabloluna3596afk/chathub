# A conversation whose assistant no longer serves its inbox is mute: nobody answers it and it is not in the team's queue.
# The assistant now connected to the inbox carries on; without one, the conversation goes to the team.
class Captain::Conversation::OrphanRescue
  # An older message is not worth an automatic answer: a person decides what to say.
  MAX_REPLY_AGE = 24.hours

  def self.candidates(scope = ::Conversation)
    scope.attended_by_ai.where(assignee_id: nil).where(
      'NOT EXISTS (SELECT 1 FROM captain_inboxes WHERE captain_inboxes.inbox_id = conversations.inbox_id ' \
      'AND captain_inboxes.captain_assistant_id = conversations.assignee_agent_bot_id)'
    )
  end

  # Whether Captain may answer this conversation now: plan, key, feature, channel, audience and schedule.
  def self.can_answer?(conversation, assistant)
    conversation.inbox.captain_assistant == assistant && conversation.inbox.captain_active? &&
      Captain::Conversation::TurnAuthority.available?(conversation, assistant) &&
      assistant.engages?(conversation.contact, conversation)
  end

  def self.recent?(conversation, message)
    message.created_at > MAX_REPLY_AGE.ago && conversation.can_reply?
  end

  # owner_deleted: deleting an assistant leaves its conversations without an owner, so they no longer say whose they were.
  def initialize(conversation, owner_deleted: false)
    @conversation = conversation
    @owner_deleted = owner_deleted
    @successor = conversation.inbox.captain_assistant
  end

  def perform
    return hand_off(conversation.ai_assignee, :assistant_disconnected) { orphan? } unless successor && self.class.can_answer?(conversation, successor)
    return unless adopt

    message = Captain::Conversation::Turn.unanswered_message(conversation)
    return unless message
    return hand_off(successor, :customer_unanswered) { still_unanswered?(message) } unless worth_retrying?(message)

    Captain::Conversation::ResponseSchedulerService.new(message: message).reschedule
  end

  private

  attr_reader :conversation, :successor

  def adopt
    conversation.with_lock do
      next unless orphan?

      conversation.update!(ai_assignee: successor)
      true
    end
  end

  # A turn whose tools already changed something is never run again; the team takes the conversation, as in the silence watchdog.
  def worth_retrying?(message)
    self.class.recent?(conversation, message) && !Captain::Assistant::TransientErrors.message_side_effect?(message.id)
  end

  def hand_off(assistant, reason, &)
    Captain::Conversation::TeamHandoff.new(conversation, assistant, reason: reason).perform(&)
  end

  def orphan?
    return false unless conversation.pending? && conversation.assignee_id.nil?
    return @owner_deleted if conversation.ai_assignee_type.nil?

    conversation.captain_attended? && !CaptainInbox.exists?(inbox_id: conversation.inbox_id, captain_assistant_id: conversation.assignee_agent_bot_id)
  end

  def still_unanswered?(message)
    Captain::Conversation::Turn.unanswered_message(conversation) == message
  end
end
