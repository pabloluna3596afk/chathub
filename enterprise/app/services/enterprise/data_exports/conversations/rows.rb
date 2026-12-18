module Enterprise::DataExports::Conversations::Rows
  include ::Captain::AssistantOutcomeClassification

  private

  def measured_values(ids)
    super.tap do |result|
      if metric_columns.include?('last_captain_handoff_at')
        ConversationOutcome.where(account_id: @account.id, conversation_id: ids).where(handoff(ConversationOutcome.arel_table))
                           .group(:conversation_id).maximum(:handoff_at).each { |id, at| result[id]['last_captain_handoff_at'] = at }
      end
      add_sla_values(result, ids) if metric_columns.intersect?(%w[sla_policy_name sla_status])
    end
  end

  def add_sla_values(result, ids)
    AppliedSla.where(account_id: @account.id, conversation_id: ids).joins(:sla_policy)
              .pluck(:conversation_id, :sla_status, SlaPolicy.arel_table[:name]).each do |id, status, name|
      result[id].merge!('sla_policy_name' => name, 'sla_status' => status)
    end
  end
end
