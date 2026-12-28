class OpportunitySerializer
  def initialize(opportunity)
    @opportunity = opportunity
  end

  def as_json(*)
    record_payload
      .merge(stage_payload)
      .merge(contact_payload)
      .merge(assignee_payload)
      .merge(source_payload)
      .merge(closure_payload)
      .merge(timestamp_payload)
  end

  private

  attr_reader :opportunity

  def stage_payload
    stage = opportunity.pipeline_stage
    { stage: { id: stage.id, name: stage.name, kind: stage.kind, color: stage.color, position: stage.position,
               system_key: stage.system_key, stale_after_days: stage.stale_after_days } }
  end

  def contact_payload
    contact = opportunity.contact
    { contact: { id: contact.id, name: contact.name, thumbnail: contact.avatar_url, phone_number: contact.phone_number } }
  end

  def assignee_payload
    assignee = opportunity.assignee
    { assignee: assignee && { id: assignee.id, name: assignee.name, thumbnail: assignee.avatar_url } }
  end

  def lost_reason_payload
    reason = opportunity.lost_reason
    { lost_reason: reason && { id: reason.id, name: reason.name } }
  end

  def record_payload
    { id: opportunity.id, status: opportunity.status, conversation_id: opportunity.conversation&.id,
      conversation_display_id: opportunity.conversation&.display_id, inbox_id: opportunity.inbox_id,
      inbox_name: opportunity.conversation&.inbox&.name,
      movement_at: opportunity.movement_at.to_f }
  end

  def source_payload
    { source: opportunity.source, source_details: opportunity.source_details, amount: opportunity.amount&.to_s,
      currency: opportunity.currency }
  end

  def closure_payload
    { lost_reason: lost_reason_payload[:lost_reason], lost_note: opportunity.lost_note }
  end

  def timestamp_payload
    { stage_entered_at: opportunity.stage_entered_at.to_i, days_in_stage: opportunity.days_in_stage,
      stale: opportunity.stale?, closed_at: opportunity.closed_at&.to_i,
      created_at: opportunity.created_at.to_i, updated_at: opportunity.updated_at.to_i }
  end
end
