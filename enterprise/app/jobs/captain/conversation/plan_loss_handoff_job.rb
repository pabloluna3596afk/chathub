# The account lost the Captain feature (plan change or switched off): every conversation the assistant was
# answering goes to the team with a private note, so none is left without an answer. Nothing is sent to customers.
class Captain::Conversation::PlanLossHandoffJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find_by(id: account_id)
    return if account.blank? || account.feature_enabled?('captain_integration')

    account.conversations.pending.attended_by_ai.where(assignee_id: nil).find_each(batch_size: 100) { |conversation| hand_off(conversation) }
  end

  def self.hand_off(conversation)
    assistant = conversation.inbox.captain_assistant
    Captain::Conversation::TeamHandoff.new(conversation, assistant, reason: :plan_without_captain).perform { conversation.captain_attended? }
  end

  private

  # One conversation failing never leaves the others mute.
  def hand_off(conversation)
    self.class.hand_off(conversation)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
  end
end
