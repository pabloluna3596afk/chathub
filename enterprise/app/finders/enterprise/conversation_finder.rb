module Enterprise::ConversationFinder
  def conversations_base_query
    query = super.includes(inbox: [:captain_inbox, { captain_assistant: { avatar_attachment: :blob } }])
    query = query.preload(:label_learning_suggestion, account: :labels) if current_account.label_suggestions_on?
    return query unless current_account.feature_enabled?('sla')

    query.includes(:applied_sla, :sla_events, inbox: :working_hours)
  end
end
