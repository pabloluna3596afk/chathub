module AutomationRules::OpportunityActions
  private

  def create_opportunity(_params)
    return unless @account.feature_enabled?('sales_pipeline') && @account.pipeline_stages.exists?

    stage = @account.pipeline_stages.find_by!(system_key: 'new', kind: 'open')
    contact = @conversation.contact
    return if contact.blank? || Opportunity.open.exists?(account_id: @account.id, contact_id: contact.id)

    source, source_details = Opportunities::SourceResolver.new(conversation: @conversation).perform
    Opportunities::CreateService.new(
      account: @account,
      contact: contact,
      attributes: { conversation: @conversation, assignee_id: @conversation.assignee_id, pipeline_stage_id: stage.id },
      source: source,
      source_details: source_details,
      actor_type: 'automation',
      automation_rule_id: @rule.id
    ).perform
  rescue CustomExceptions::OpenOpportunityExists
    nil
  end

  def move_opportunity_stage(params)
    return unless @account.feature_enabled?('sales_pipeline') && @account.pipeline_stages.exists?

    contact = @conversation.contact
    return if contact.blank?

    opportunity = Opportunity.open.find_by(account_id: @account.id, contact_id: contact.id)
    return unless opportunity

    stage = @account.pipeline_stages.find_by!(id: params.first, kind: 'open')

    Opportunities::MoveService.new(
      opportunity: opportunity,
      stage: stage,
      reason: 'automation',
      actor_type: 'automation',
      automation_rule_id: @rule.id,
      forward_only: false
    ).perform
  end
end
