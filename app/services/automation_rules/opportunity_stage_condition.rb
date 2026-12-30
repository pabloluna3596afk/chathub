class AutomationRules::OpportunityStageCondition
  # The sales stay stored when an account loses Sales, but its rules must stop reacting to them.
  def self.unavailable?(rule, account)
    rule.conditions.any? { |condition| condition['attribute_key'] == 'opportunity_stage' } && !account.feature_enabled?('sales_pipeline')
  end

  def self.build(condition, index, bindings)
    stage_ids_key = "opportunity_stage_ids_#{index}"
    matches = <<~SQL.squish
      EXISTS (
        SELECT 1 FROM opportunities
        INNER JOIN pipeline_stages ON pipeline_stages.id = opportunities.pipeline_stage_id
        WHERE opportunities.account_id = conversations.account_id
          AND opportunities.contact_id = conversations.contact_id
          AND opportunities.status = 'open'
          AND pipeline_stages.account_id = conversations.account_id
          AND pipeline_stages.kind = 'open'
          AND opportunities.pipeline_stage_id IN (:#{stage_ids_key})
      )
    SQL
    bindings[stage_ids_key] = condition['values']
    matches = "NOT #{matches}" if condition['filter_operator'] == 'not_equal_to'
    " (#{matches}) #{condition['query_operator']} "
  end
end
