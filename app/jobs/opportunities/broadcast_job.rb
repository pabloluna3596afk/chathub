# Realtime events of a sale. Access and data are read when the job runs, never when it is queued:
# in between, a person can lose the inbox or the account can turn Sales off.
class Opportunities::BroadcastJob < ApplicationJob
  queue_as :critical

  def perform(event_name, account_id, opportunity_id)
    account = Account.find_by(id: account_id)
    return unless account&.feature_enabled?('sales_pipeline')
    return deliver(Opportunities::AudienceService.everyone_tokens(account), event_name, account, id: opportunity_id) if deletion?(event_name)

    opportunity = account.opportunities.find_by(id: opportunity_id)
    return unless opportunity

    deliver(Opportunities::AudienceService.for_opportunity(opportunity).tokens, event_name, account,
            opportunity: OpportunitySerializer.new(opportunity).as_json)
  end

  private

  # Nothing remains to decide who could see it, so everyone gets a bare id that says nothing about the sale.
  def deletion?(event_name)
    event_name == Events::Types::OPPORTUNITY_DELETED
  end

  def deliver(tokens, event_name, account, data)
    ActionCableBroadcastJob.perform_now(tokens, event_name, data.merge(account_id: account.id))
  end
end
