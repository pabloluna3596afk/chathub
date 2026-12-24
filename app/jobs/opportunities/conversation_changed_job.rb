# Tells open screens to reload the sales of a conversation. It carries no data of the sales, and one event
# covers all of them however long the history is.
class Opportunities::ConversationChangedJob < ApplicationJob
  queue_as :critical

  # Someone may have lost or gained the conversation. Whoever lost it is no longer in the audience: everyone else is
  # asked to check their open sales, without any identifier.
  def self.access_changed(conversation)
    enqueue(conversation, access_changed: true)
  end

  def self.moved(conversation)
    enqueue(conversation, access_changed: false)
  end

  def self.invalidate_everything(account, tokens: Opportunities::AudienceService.everyone_tokens(account))
    ActionCableBroadcastJob.perform_now(tokens, Events::Types::OPPORTUNITY_INVALIDATED, { account_id: account.id, access_changed: true })
  end

  def self.enqueue(conversation, access_changed:)
    account = conversation&.account
    return unless account&.feature_enabled?('sales_pipeline') && account.opportunities.exists?(conversation_id: conversation.id)

    perform_later(conversation.id, access_changed: access_changed)
  end
  private_class_method :enqueue

  def perform(conversation_id, access_changed:)
    conversation = Conversation.find_by(id: conversation_id)
    account = conversation&.account
    return unless account&.feature_enabled?('sales_pipeline')

    audience = Opportunities::AudienceService.new(account: account, conversation: conversation).tokens
    ActionCableBroadcastJob.perform_now(audience, Events::Types::OPPORTUNITY_INVALIDATED,
                                        { account_id: account.id, conversation_id: conversation_id, access_changed: access_changed })
    return unless access_changed

    self.class.invalidate_everything(account, tokens: Opportunities::AudienceService.everyone_tokens(account) - audience)
  end
end
