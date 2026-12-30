class NotificationFinder
  attr_reader :current_user, :current_account, :params

  RESULTS_PER_PAGE = 15

  def initialize(current_user, current_account, params = {})
    @current_user = current_user
    @current_account = current_account
    @params = params
    set_up
  end

  def notifications
    @notifications.page(current_page).per(RESULTS_PER_PAGE).order(last_activity_at: sort_order)
  end

  def unread_count
    if type_included?('read')
      # If we're including read notifications, filter to unread
      @notifications.where(read_at: nil).count
    else
      # Already filtered to unread notifications, just count
      @notifications.count
    end
  end

  def count
    @notifications.count
  end

  def accessible_conversation_ids(conversation_ids)
    return conversation_ids if conversation_ids.blank? || all_conversations_accessible?

    accessible_conversations.where(id: conversation_ids).pluck(:id)
  end

  def conversation_accessible?(conversation_id)
    accessible_conversation_ids([conversation_id]).include?(conversation_id)
  end

  def accessible_opportunity_ids(opportunity_ids)
    return [] if opportunity_ids.blank? || !current_account.feature_enabled?('sales_pipeline')

    Opportunities::PermissionFilterService.new(
      current_account.opportunities.where(id: opportunity_ids), current_user, current_account
    ).perform.pluck(:id)
  end

  def primary_actor_accessible?(type, id)
    case type
    when 'Conversation' then conversation_accessible?(id)
    when 'Opportunity' then accessible_opportunity_ids([id]).include?(id)
    else true
    end
  end

  private

  def set_up
    find_all_notifications
    filter_snoozed_notifications
    filter_read_notifications
  end

  def find_all_notifications
    @notifications = current_user.notifications.where(account_id: @current_account.id)
    @notifications = @notifications.where.not(notification_type: :opportunity_stale) unless current_account.feature_enabled?('sales_pipeline')

    context = { user: current_user, account: current_account, account_user: account_user }
    tasks = InternalTaskPolicy::Scope.new(context, InternalTask).resolve
    ordinary = @notifications.where.not(notification_type: :internal_task_due)
    unless all_conversations_accessible?
      ordinary = ordinary.where(primary_actor_type: 'Opportunity').or(
        ordinary.where(primary_actor_type: 'Conversation', primary_actor_id: accessible_conversations.select(:id))
      )
    end
    @notifications = ordinary.or(@notifications.where(notification_type: :internal_task_due, secondary_actor_id: tasks.select(:id)))
  end

  def all_conversations_accessible?
    account_user&.administrator?
  end

  def accessible_conversations
    conversations = @current_account.conversations
    return conversations.none unless account_user
    return conversations if account_user&.administrator?

    conversations.where(inbox_id: current_user.inboxes.where(account_id: @current_account.id).select(:id))
                 .or(conversations.where(team_id: current_user.teams.where(account_id: @current_account.id).select(:id)))
  end

  def account_user
    @account_user ||= @current_account.account_users.find_by(user_id: current_user.id)
  end

  def filter_snoozed_notifications
    @notifications = @notifications.where(snoozed_until: nil) unless type_included?('snoozed')
  end

  def filter_read_notifications
    @notifications = @notifications.where(read_at: nil) unless type_included?('read')
  end

  def type_included?(type)
    (params[:includes] || []).include?(type)
  end

  def current_page
    params[:page] || 1
  end

  def sort_order
    params[:sort_order] || :desc
  end
end

NotificationFinder.prepend_mod_with('NotificationFinder')
