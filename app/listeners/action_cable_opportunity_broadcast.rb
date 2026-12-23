module ActionCableOpportunityBroadcast
  def opportunity_created(event)
    broadcast_opportunity(event, Events::Types::OPPORTUNITY_CREATED)
  end

  def opportunity_updated(event)
    broadcast_opportunity(event, Events::Types::OPPORTUNITY_UPDATED)
  end

  def opportunity_deleted(event)
    opportunity, account = event.data.values_at(:opportunity, :account)
    return unless account&.feature_enabled?('sales_pipeline')

    broadcast(account, opportunity_tokens(account, opportunity), Events::Types::OPPORTUNITY_DELETED, { id: opportunity.id })
  end

  private

  def broadcast_opportunity(event, event_name)
    opportunity, account = event.data.values_at(:opportunity, :account)
    return unless account&.feature_enabled?('sales_pipeline')

    broadcast(account, opportunity_tokens(account, opportunity), event_name,
              { opportunity: OpportunitySerializer.new(opportunity).as_json })
  end

  def opportunity_tokens(account, opportunity)
    user_tokens(account, Opportunities::AudienceService.new(opportunity).perform)
  end
end
