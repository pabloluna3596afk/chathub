module Enterprise::Api::V1::Accounts::Contacts::ConversationsController
  private

  def permitted_conversations
    query = super
    Current.account.label_suggestions_on? ? query.preload(:label_learning_suggestion, account: :labels) : query
  end
end
