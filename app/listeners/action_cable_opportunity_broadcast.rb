module ActionCableOpportunityBroadcast
  def opportunity_created(event)
    broadcast_opportunity(event, Events::Types::OPPORTUNITY_CREATED)
  end

  def opportunity_updated(event)
    broadcast_opportunity(event, Events::Types::OPPORTUNITY_UPDATED)
  end

  def opportunity_deleted(event)
    broadcast_opportunity(event, Events::Types::OPPORTUNITY_DELETED)
  end

  private

  def broadcast_opportunity(event, event_name)
    opportunity, account = event.data.values_at(:opportunity, :account)
    return unless opportunity && account&.feature_enabled?('sales_pipeline')

    Opportunities::BroadcastJob.perform_later(event_name, account.id, opportunity.id)
  end
end
