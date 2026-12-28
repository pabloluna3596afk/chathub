class Calendar::ReconcileBookingHoldJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(id)
    hold = CalendarBookingHold.find_by(id: id)
    return unless hold && hold.expires_at <= Time.current

    Integrations::GoogleCalendar::EventService.new(account: hold.account, user: hold.actor, connection: hold.calendar_connection)
                                              .reconcile_booking_hold!(hold)
  rescue StandardError => e
    hold.update!(expires_at: Time.current + CalendarBookingHold::LIFETIME) if hold&.persisted?
    ChatwootExceptionTracker.new(e, account: hold&.account).capture_exception
  end
end
