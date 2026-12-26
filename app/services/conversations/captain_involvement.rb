# Which conversations Captain took part in, whatever their status is now: it owns them, handed them off, or wrote
# to the customer at least once. Private notes do not count, and neither do the messages of other bots.
class Conversations::CaptainInvolvement
  # Literal values, so that Postgres can match the partial index index_messages_on_captain_replies.
  REPLY_SQL = "messages.sender_type = 'Captain::Assistant' AND messages.message_type = #{Message.message_types[:outgoing]} " \
              'AND messages.private = FALSE'.freeze
  HUMAN_SQL = "messages.sender_type = 'User' AND messages.message_type = #{Message.message_types[:outgoing]} " \
              'AND messages.private = FALSE'.freeze
  OWNERSHIP_SQL = "conversations.ai_assignee_type = 'Captain::Assistant' OR conversations.captain_handed_off_at IS NOT NULL".freeze

  # Without `conversation_ids` it covers the whole account.
  def initialize(account_id, conversation_ids: nil)
    @account_id = account_id
    @conversation_ids = conversation_ids
  end

  # A union keeps one index scan per source. Conditions joined by OR would probe every conversation of the account.
  def subquery
    sources.map(&:to_sql).join(' UNION ')
  end

  def ids
    Conversation.connection.select_values(subquery).to_set
  end

  # Involved ids and the ones a person wrote to, in ONE query (a union of every source plus the people's replies).
  # Only meaningful with `conversation_ids`.
  def involved_and_human
    unions = sources.map { |source| "SELECT s.id, 'involved' AS kind FROM (#{source.to_sql}) AS s(id)" }
    unions << "SELECT h.id, 'human' AS kind FROM (#{human_replies.to_sql}) AS h(id)"
    rows = Conversation.connection.select_rows(unions.join(' UNION '))
    [rows.select { |_, kind| kind == 'involved' }.to_set { |id, _| id.to_i },
     rows.select { |_, kind| kind == 'human' }.to_set { |id, _| id.to_i }]
  end

  # Whether a person (not a bot) wrote to the customer in the conversation.
  def self.human_reply_sql(conversation_ref = 'conversations')
    'EXISTS (SELECT 1 FROM messages human_replies ' \
      "WHERE human_replies.conversation_id = #{conversation_ref}.id AND human_replies.account_id = #{conversation_ref}.account_id " \
      "AND human_replies.message_type = #{Message.message_types[:outgoing]} AND human_replies.private = FALSE " \
      "AND human_replies.sender_type = 'User')"
  end

  def human_reply?
    in_scope(Message.unscoped).where(HUMAN_SQL).exists?
  end

  def any?
    sources.any?(&:exists?)
  end

  private

  def sources
    [owned, replied]
  end

  def owned
    conversations = Conversation.where(account_id: @account_id).where(OWNERSHIP_SQL)
    conversations = conversations.where(id: @conversation_ids) if @conversation_ids
    conversations.select('conversations.id')
  end

  def replied
    in_scope(Message.unscoped).where(REPLY_SQL).select('messages.conversation_id')
  end

  def human_replies
    in_scope(Message.unscoped).where(HUMAN_SQL).select('messages.conversation_id')
  end

  def in_scope(relation)
    relation = relation.where(account_id: @account_id)
    @conversation_ids ? relation.where(conversation_id: @conversation_ids) : relation
  end
end

Conversations::CaptainInvolvement.prepend_mod_with('Conversations::CaptainInvolvement')
