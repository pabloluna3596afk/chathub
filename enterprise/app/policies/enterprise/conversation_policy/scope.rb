module Enterprise::ConversationPolicy::Scope
  def resolve
    conversations = super
    return conversations if account_user&.custom_role_id.blank?

    permissions = account_user.permissions
    return conversations if permissions.include?('conversation_manage')

    permitted = conversations.none
    if permissions.include?('conversation_unassigned_manage')
      permitted = permitted.or(conversations.where(assignee_id: nil, assignee_agent_bot_id: nil))
    end
    if permissions.include?('conversation_participating_manage')
      participants = ConversationParticipant.where(account_id: account.id, user_id: user.id).select(:conversation_id)
      permitted = permitted.or(conversations.where(id: participants))
    end
    if permissions.intersect?(%w[conversation_unassigned_manage conversation_participating_manage])
      permitted = permitted.or(conversations.where(assignee_id: user.id))
    end
    permitted
  end
end
