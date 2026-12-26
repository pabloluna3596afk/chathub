# The last net: a conversation Captain owns whose customer has been waiting with nothing under way, whatever the cause
# (a lost job, a discarded reply, a failure nobody handled). Captain gets one more try; after that, a person.
# A pending conversation without an owner is left alone: it was never assigned to Captain.
class Captain::Conversation::SilenceWatchdog
  WAIT = 5.minutes
  BATCH_SIZE = 50
  CLAIM_KEY = 'captain_silence_claim'.freeze

  # Literal conditions, so the partial index on the conversations Captain handles serves the query.
  ATTENDED_SQL = 'conversations.status = 2 AND conversations.assignee_id IS NULL ' \
                 "AND conversations.ai_assignee_type = 'Captain::Assistant'".freeze
  CLAIMED_AT_SQL = "COALESCE((conversations.additional_attributes -> '#{CLAIM_KEY}' ->> 'at')::bigint, 0)".freeze

  class << self
    def attended
      ::Conversation.joins(:account, :inbox).merge(::Account.active).where(ATTENDED_SQL).order(:last_activity_at).limit(BATCH_SIZE)
    end

    def waiting
      attended.where('conversations.last_activity_at <= ?', WAIT.ago)
              .where("#{CLAIMED_AT_SQL} <= ?", WAIT.ago.to_i)
              .where.not(id: ::FlowRun.where(state: %i[running waiting]).select(:conversation_id))
              .where("(#{last_speaker_sql}) = ?", ::Message.message_types[:incoming])
    end

    private

    # Mirrors Captain::Conversation::Turn.unanswered_message, which decides again for each conversation.
    def last_speaker_sql
      ::Message.where(private: false, message_type: %i[incoming outgoing]).not_automated
               .where('messages.conversation_id = conversations.id')
               .where("((messages.content_attributes #>> '{}')::jsonb -> 'email' ->> 'auto_reply') IS DISTINCT FROM 'true'")
               .reorder(id: :desc).limit(1).select(:message_type).to_sql
    end
  end

  def initialize(conversation)
    @conversation = conversation
    @assistant = conversation.ai_assignee
  end

  # Returns :retried, :handed_off or nil.
  def perform
    @message = Captain::Conversation::Turn.unanswered_message(conversation)
    return unless message && message.created_at <= WAIT.ago && !turn_running?

    case claim
    when :first then worth_retrying? ? retry_reply : hand_off
    when :again then hand_off
    end
  end

  private

  attr_reader :conversation, :assistant, :message

  def turn_running?
    turn = Captain::Conversation::TurnAuthority.capture(conversation, assistant, message.id)
    turn && Captain::Conversation::TurnAuthority.running?(conversation, turn)
  end

  # Writes down the attempt before acting, so two runs never act twice and a failure waits for its turn again.
  # Returns :first or :again for this message, nil when there is nothing to do.
  def claim
    conversation.with_lock do
      previous = conversation.additional_attributes[CLAIM_KEY] || {}
      next unless still_waiting? && previous.fetch('at', 0) <= WAIT.ago.to_i

      conversation.update!(additional_attributes: conversation.additional_attributes.merge(
        CLAIM_KEY => { 'message_id' => message.id, 'at' => Time.current.to_i }
      ))
      previous['message_id'] == message.id ? :again : :first
    end
  end

  def still_waiting?
    conversation.captain_attended? && conversation.assignee_id.nil? && Captain::Conversation::Turn.unanswered_message(conversation) == message
  end

  # Never repeats a turn whose tools already changed something (an order, a booking).
  def worth_retrying?
    Captain::Conversation::OrphanRescue.recent?(conversation, message) &&
      Captain::Conversation::OrphanRescue.can_answer?(conversation, assistant) &&
      !Captain::Assistant::TransientErrors.message_side_effect?(message.id)
  end

  def retry_reply
    Captain::Conversation::ResponseSchedulerService.new(message: message).reschedule
    :retried
  end

  def hand_off
    :handed_off if Captain::Conversation::TeamHandoff.new(conversation, assistant, reason: :customer_unanswered).perform { still_waiting? }
  end
end
