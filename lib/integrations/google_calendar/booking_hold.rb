class Integrations::GoogleCalendar::BookingHold
  def initialize(engine)
    @engine = engine
    @account = engine.send(:account)
    @connection = engine.send(:connection)
  end

  def reserve(params, first, last, operation:, booking: nil)
    calendars = booking ? booking.calendars : [@connection.connection_calendars.find_by!(external_id: params.fetch(:calendar_id))]
    return unless booking || @account.calendar_resources.exists?(calendar_connection_calendar_id: calendars.map(&:id))

    attributes = attributes_for(params, [first, last], operation: operation, booking: booking, calendars: calendars)
    CalendarBookingHold.reserve!(attributes) do
      recheck_local!(calendars, params, attributes)
    end
  rescue Integrations::GoogleCalendar::EventService::SlotBusy
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'resource_busy')
  end

  def write(hold)
    @engine.send(:assert_booking_lock!)
    yield
  rescue StandardError => e
    rejected = e.is_a?(Integrations::GoogleCalendar::Client::Error) && e.code.to_i.between?(400, 499) && [408, 409].exclude?(e.code.to_i)
    hold.destroy! if hold && (rejected || !@engine.booking_write_started)
    raise
  end

  def confirm(hold)
    return yield unless hold

    hold.with_lock do
      record = yield
      hold.destroy!
      record
    end
  end

  private

  def attributes_for(params, range, operation:, booking:, calendars:)
    { account: @account, calendar_connection: @connection, actor: @engine.send(:user),
      external_calendar_id: params.fetch(:calendar_id), calendar_ids: calendars.map(&:external_id).uniq.sort,
      google_event_id: operation == 'created' ? SecureRandom.hex(16) : params.fetch(:event_id),
      idempotency_key: operation == 'created' ? params[:idempotency_key].presence : nil,
      start_at: range.first, end_at: range.last + (booking&.buffer_minutes || 0).minutes,
      data: { 'operation' => operation, 'params' => params.as_json, 'resources' => resource_snapshot(booking) } }
  end

  def resource_snapshot(booking)
    return unless booking

    booking.attributes.transform_keys { |key| key.to_s.end_with?('_minutes') ? key : "#{key}_id" }
           .transform_values { |value| value.is_a?(ApplicationRecord) ? value.id : value }
  end

  def recheck_local!(calendars, params, attributes)
    existing = @connection.calendar_events.find_by(google_event_id: params[:event_id]) if params[:event_id]
    calendars.each do |calendar|
      engine = Integrations::GoogleCalendar::EventService.new(account: @account, user: @engine.send(:user), connection: calendar.calendar_connection)
      engine.send(:ensure_local_slot_available!, calendar.external_id, attributes[:start_at], attributes[:end_at], except_record_id: existing&.id)
    end
  end
end
