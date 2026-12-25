module Enterprise::Conversations::FilterService
  def base_relation
    query = super.includes(inbox: :captain_inbox)
    @account.label_suggestions_on? ? query.preload(:label_learning_suggestion, account: :labels) : query
  end
end
