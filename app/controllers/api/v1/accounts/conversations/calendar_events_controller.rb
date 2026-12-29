class Api::V1::Accounts::Conversations::CalendarEventsController < Api::V1::Accounts::Conversations::BaseController
  def index
    Integrations::GoogleCalendar::EventService.refresh_upcoming_invitations(
      Current.account, Current.account.calendar_events.where(conversation_id: @conversation.id), user: Current.user
    )
    access = Calendar::Access.new(account: Current.account, user: Current.user)
    payloads = Integrations::GoogleCalendar::EventService.conversation_payloads(@conversation)
    records = @conversation.account.calendar_events.where(conversation_id: @conversation.id).index_by(&:google_event_id)
    payloads.each { |payload| payload[:read_only] = !access.event_allowed?(records.fetch(payload[:id])) }
    render json: { payload: payloads }
  end
end
