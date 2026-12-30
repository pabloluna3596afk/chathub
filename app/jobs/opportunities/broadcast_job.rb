# Realtime events of a sale. Access and data are read when the job runs, never when it is queued:
# in between, a person can lose the inbox or the account can turn Sales off.
# Nothing remains of a deleted sale to decide who could see it, so screens are only asked to check what they show.
class Opportunities::BroadcastJob < ApplicationJob
  queue_as :critical

  def perform(event_name, account_id, opportunity_id)
    account = Account.find_by(id: account_id)
    return unless account&.feature_enabled?('sales_pipeline')
    return Opportunities::ConversationChangedJob.invalidate_everything(account) if event_name == Events::Types::OPPORTUNITY_DELETED

    opportunity = account.opportunities.find_by(id: opportunity_id)
    return unless opportunity

    tokens = Opportunities::AudienceService.for_opportunity(opportunity).tokens
    tokens &= Contacts::AudienceService.tokens(opportunity.contact) if opportunity.conversation_id.nil?
    ActionCableBroadcastJob.perform_now(tokens, event_name,
                                        { account_id: account.id, opportunity: OpportunitySerializer.new(opportunity).as_json })
  end
end
