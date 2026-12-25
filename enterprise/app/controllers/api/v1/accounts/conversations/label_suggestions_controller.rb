# The team's ×: the proposal goes away for everyone in this chat and is not proposed again. Anyone who can see the chat
# can do it, which is the same rule as putting a label on it by hand. Nothing is labelled and nothing is sent.
class Api::V1::Accounts::Conversations::LabelSuggestionsController < Api::V1::Accounts::Conversations::BaseController
  def destroy
    suggestion = LabelLearning::Suggestion.find_by(conversation_id: @conversation.id, account_id: Current.account.id)
    if suggestion&.pending?
      suggestion.update!(status: :dismissed)
      LabelLearning::Broadcast.call(@conversation)
    end
    head :ok
  end
end
