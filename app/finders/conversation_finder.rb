class ConversationFinder # rubocop:disable Metrics/ClassLength
  attr_reader :current_user, :current_account, :params

  DEFAULT_STATUS = 'open'.freeze
  SORT_OPTIONS = Conversations::Sort::SORT_OPTIONS
  CAPTAIN_TABS = %w[now passed resolved all].freeze
  # assumptions
  # inbox_id if not given, take from all conversations, else specific to inbox
  # assignee_type if not given, take 'all'
  # conversation_status if not given, take 'open'

  # response of this class will be of type
  # {conversations: [array of conversations], count: {open: count, resolved: count}}

  # params
  # assignee_type, inbox_id, :status

  def initialize(current_user, params)
    @current_user = current_user
    @current_account = Current.account
    @params = params
  end

  def perform
    set_up

    mine_count, unassigned_count, assigned_count, all_count = set_count_for_all_conversations

    filter_by_assignee_type

    {
      conversations: conversations,
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count,
        ai_count: ai_count,
        captain_waiting_count: captain_waiting_count
      }
    }
  end

  def perform_meta_only
    set_up

    mine_count, unassigned_count, assigned_count, all_count = set_count_for_all_conversations

    {
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count,
        ai_count: ai_count,
        captain_waiting_count: captain_waiting_count
      }
    }
  end

  private

  def set_up
    set_team
    set_assignee_type

    find_all_conversations
    filter_by_status unless params[:q]
    filter_by_team
    filter_by_labels
    filter_by_query
    filter_by_source_id
  end

  def set_assignee_type
    @assignee_type = params[:assignee_type]
  end

  def set_team
    @team = current_account.teams.find(params[:team_id]) if params[:team_id]
  end

  def find_conversation_by_inbox
    @conversations = current_account.conversations

    return unless params[:inbox_id]

    inbox_ids = @current_user.assigned_inboxes.where(id: params[:inbox_id]).pluck(:id)
    @conversations = @conversations.where(inbox_id: inbox_ids)
  end

  def find_all_conversations
    find_conversation_by_inbox
    # Apply permission-based filtering
    @conversations = Conversations::PermissionFilterService.new(
      @conversations,
      current_user,
      current_account
    ).perform
    @visible_conversations = @conversations
    filter_by_conversation_type if params[:conversation_type]
    @conversations
  end

  def filter_by_assignee_type
    case @assignee_type
    when 'me'
      @conversations = @conversations.assigned_to(current_user)
    when 'unassigned'
      @conversations = @conversations.queue_unassigned
    when 'assigned'
      @conversations = @conversations.assigned
    end
    @conversations
  end

  def filter_by_conversation_type
    case @params[:conversation_type]
    when 'mention'
      conversation_ids = current_account.mentions.where(user: current_user).pluck(:conversation_id)
      @conversations = @conversations.where(id: conversation_ids)
    when 'participating'
      participant_conversation_ids = ConversationParticipant.where(account_id: current_account.id, user_id: current_user.id).select(:conversation_id)
      @conversations = @conversations.where(id: participant_conversation_ids)
    when 'unattended'
      @conversations = @conversations.unattended
    when 'captain'
      @conversations = @conversations.involving_captain(current_account.id)
      filter_by_captain_tab
    end
    @conversations
  end

  # The tabs of the Captain view. 'all' (or none) lists everything Captain took part in.
  def filter_by_captain_tab
    case captain_tab
    when 'now' then @conversations = @conversations.attended_by_ai
    when 'passed' then @conversations = @conversations.captain_handed_over
    when 'resolved' then @conversations = @conversations.captain_finished
    end
  end

  def captain_tab
    return unless params[:conversation_type] == 'captain'

    CAPTAIN_TABS.include?(params[:captain_tab]) ? params[:captain_tab] : 'all'
  end

  def filter_by_query
    return unless params[:q]

    allowed_message_types = [Message.message_types[:incoming], Message.message_types[:outgoing]]
    content_matches = TextMatcher.new(params[:q]).any_of('messages.content')
    @conversations = conversations.joins(:messages).where(content_matches)
                                  .where(messages: { message_type: allowed_message_types }).includes(:messages)
                                  .where(content_matches)
                                  .where(messages: { message_type: allowed_message_types })
  end

  def filter_by_status
    status = params[:status] || default_status
    return if status == 'all'
    # The status only means something in the "all" tab: the others are defined by who has the conversation.
    return if %w[now passed resolved].include?(captain_tab)

    @conversations = @conversations.displayed_as(status)
  end

  # The Captain view is a history, so it lists every status until one is chosen.
  def default_status
    params[:conversation_type] == 'captain' ? 'all' : DEFAULT_STATUS
  end

  def filter_by_team
    return unless @team

    @conversations = @conversations.where(team: @team)
  end

  def filter_by_labels
    return unless params[:labels]

    @conversations = @conversations.tagged_with(params[:labels], any: true)
  end

  def filter_by_source_id
    return unless params[:source_id]

    @conversations = @conversations.joins(:contact_inbox)
    @conversations = @conversations.where(contact_inboxes: { source_id: params[:source_id] })
  end

  def set_count_for_all_conversations
    return legacy_count_for_all_conversations if @conversations.limit_value || @conversations.offset_value || @conversations.eager_loading?

    # develop's fast count leaves AgentBot-owned rows out of unassigned_count (the list keeps them); only the Captain exclusion is new.
    unassigned_sql = "conversations.assignee_agent_bot_id IS NULL AND #{Conversation::QUEUE_UNASSIGNED_SQL}"
    counts = @conversations.unscope(:order).pick(
      Arel.sql("COUNT(*) FILTER (WHERE assignee_id = #{current_user.id})"),
      Arel.sql("COUNT(*) FILTER (WHERE #{unassigned_sql})"),
      Arel.sql('COUNT(*) FILTER (WHERE assignee_id IS NOT NULL OR assignee_agent_bot_id IS NOT NULL)'),
      Arel.sql('COUNT(*)')
    )
    counts || [0, 0, 0, 0]
  end

  # What Captain is attending right now, whatever status and view are being browsed. The Captain view itself also lists
  # the conversations it already handed over or finished.
  def ai_count
    captain_counts.first
  end

  # What Captain handed over and nobody has taken yet: the red number.
  def captain_waiting_count
    captain_counts.last
  end

  # Both numbers in one query, shared by the two meta keys.
  def captain_counts
    @captain_counts ||= @visible_conversations.unscope(:order).pick(
      Arel.sql("COUNT(*) FILTER (WHERE #{Conversation::CAPTAIN_ATTENDED_SQL})"),
      Arel.sql("COUNT(*) FILTER (WHERE #{Conversation::CAPTAIN_WAITING_SQL})")
    ) || [0, 0]
  end

  def legacy_count_for_all_conversations
    [
      @conversations.assigned_to(current_user).count,
      @conversations.queue_unassigned.count,
      @conversations.assigned.count,
      @conversations.count
    ]
  end

  def current_page
    params[:page] || 1
  end

  def conversations_base_query
    @conversations.includes(
      :taggings, :team, :contact_inbox, { assignee: { avatar_attachment: [:blob] } }, { contact: { avatar_attachment: [:blob] } }
    ).preload(:conversation_participants, :contact_owner_routing, inbox: :channel, ai_assignee: { avatar_attachment: [:blob] })
  end

  def conversations
    @conversations = conversations_base_query
    # In "Passed" the ones nobody has taken come first, then the chosen order.
    @conversations = @conversations.order(Arel.sql("(#{Conversation::CAPTAIN_WAITING_SQL}) DESC")) if captain_tab == 'passed'
    @conversations = Conversations::Sort.apply(
      @conversations,
      params[:sort_by],
      account: current_account
    )

    if params[:updated_within].present?
      @conversations.where('conversations.updated_at > ?', Time.zone.now - params[:updated_within].to_i.seconds)
    else
      @conversations.page(current_page).per(ENV.fetch('CONVERSATION_RESULTS_PER_PAGE', '25').to_i)
    end
  end
end
ConversationFinder.prepend_mod_with('ConversationFinder')
