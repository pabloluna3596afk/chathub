class Opportunities::AppointmentStageJob < ApplicationJob
  queue_as :low

  def perform(calendar_event_id)
    event = CalendarEvent.find_by(id: calendar_event_id)
    return unless event

    account = event.account
    return unless eligible?(event, account)

    opportunity = account.opportunities.open.find_by(contact_id: event.contact_id)
    return unless opportunity

    stage = account.pipeline_stages.find_by(kind: 'open', id: account.pipeline_appointment_stage_id)
    return unless stage

    Opportunities::MoveService.new(opportunity: opportunity, stage: stage, reason: 'appointment', actor_type: 'system').perform
  end

  private

  def eligible?(event, account)
    !event.discarded? && event.contact_id && account.pipeline_appointment_stage_id &&
      account.feature_enabled?('sales_pipeline') && account.pipeline_stages.exists?
  end
end
