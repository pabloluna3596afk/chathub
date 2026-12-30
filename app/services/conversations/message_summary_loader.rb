# Loads the message summary of every given conversation in two queries, so that a page
# of conversations does not query its messages one conversation at a time.
class Conversations::MessageSummaryLoader
  # Answers the same questions as Conversations::MessageSummary, from values that are already loaded
  LoadedSummary = Data.define(:last_message, :last_non_activity_message, :unread_count, :last_incoming_message)

  def self.load(conversations)
    captain_phases = load_captain_phases(conversations)
    reactions = Conversations::WhatsappReactionPreview.load(conversations)
    new(conversations).perform.to_h do |conversation|
      summary = conversation.message_summary
      [conversation.id, {
        messages: summary.last_message ? [summary.last_message.dashboard_event_data] : [],
        last_non_activity_message: summary.last_non_activity_message&.dashboard_event_data,
        unread_count: summary.unread_count,
        whatsapp_reaction: reactions[conversation.id],
        can_reply: Conversations::MessageWindowService.new(conversation, last_incoming_message: summary.last_incoming_message).can_reply?,
        captain_phase: captain_phases[conversation.id],
        captain_involved: captain_phases[conversation.id].present?
      }]
    end
  end

  # One query per account on the page: who Captain took part in and who a person wrote to.
  def self.load_captain_phases(conversations)
    conversations.group_by(&:account_id).each_with_object({}) do |(account_id, rows), phases|
      involved, human = Conversations::CaptainInvolvement.new(account_id, conversation_ids: rows.map(&:id)).involved_and_human
      rows.each do |row|
        phases[row.id] = Conversations::CaptainPhase.resolve(row, involved: involved.include?(row.id), human: human.include?(row.id))
      end
    end
  end
  private_class_method :load_captain_phases

  def initialize(conversations)
    @conversations = conversations
    @conversations_by_id = conversations.index_by(&:id)
  end

  # Returns the given conversations, so a controller can wrap the query that loads its page
  def perform
    return @conversations if @conversations_by_id.empty?

    rows = Conversations::MessageSummaryQuery.new(@conversations_by_id.keys).rows
    messages = load_messages(rows.flat_map { |row| [row.last_message_id, row.last_non_activity_message_id, row.last_incoming_message_id] })

    rows.each do |row|
      @conversations_by_id[row.conversation_id].message_summary = LoadedSummary.new(
        last_message: messages[row.last_message_id],
        last_non_activity_message: messages[row.last_non_activity_message_id],
        unread_count: row.unread_count,
        last_incoming_message: messages[row.last_incoming_message_id]
      )
    end
    @conversations
  end

  private

  def load_messages(message_ids)
    messages = Message.where(id: message_ids.compact.uniq).index_by(&:id)
    Message.preload_payload(messages.values)
    # The message payload reads the unread count from its conversation, which has to be the one holding the loaded summary
    messages.each_value { |message| message.association(:conversation).target = @conversations_by_id[message.conversation_id] }
    messages
  end
end
