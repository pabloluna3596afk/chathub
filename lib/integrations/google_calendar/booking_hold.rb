class Integrations::GoogleCalendar::BookingHold
  def initialize(engine)
    @engine = engine
    @account = engine.send(:account)
    @connection = engine.send(:connection)
  end

  def reserve(params, first, last, operation:, booking: nil)
    calendars = booking ? booking.calendars : [@connection.connection_calendars.find_by!(external_id: params.fetch(:calendar_id))]
    shared_calendars = CalendarConnectionCalendar.where(account_id: @account.id, external_id: calendars.map(&:external_id))
    return unless booking || @account.calendar_resources.exists?(calendar_connection_calendar_id: shared_calendars.select(:id))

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
    release_unwritten!(hold) if hold && (rejected || !@engine.booking_write_started)
    raise
  end

  def confirm(hold)
    return yield unless hold

    hold.with_lock do
      raise Integrations::GoogleCalendar::EventService::SlotBusy unless hold.pending?

      record = yield
      moved = hold.data.fetch('operation') == 'updated' && record.saved_changes.keys.intersect?(%w[start_at end_at])
      finalization = { 'record_id' => record.id, 'occurrence' => Calendar::NoticeOccurrence.snapshot(record),
                       'event_name' => moved ? 'rescheduled' : hold.data.fetch('operation') }
      hold.update!(state: 'finalizing', data: hold.data.merge('finalization' => finalization))
      record
    end
  end

  def repair_references!(hold, remote)
    return unless hold&.pending?
    return unless hold.data['repair_references'] || missing_reference?(hold)

    sanitize_references!(hold)
    summary = I18n.t('integration_apps.calendars.default_title')
    remote.replace(@engine.send(:client).anonymize_event(calendar_id: hold.external_calendar_id, event_id: hold.google_event_id, summary: summary))
    hold.with_lock do
      raise Integrations::GoogleCalendar::EventService::SlotBusy unless hold.pending?

      hold.update!(data: hold.data.except('repair_references'))
    end
    params = hold.data.fetch('params').deep_symbolize_keys
    [params, @engine.send(:authorized_people!, params)]
  end

  private

  def release_unwritten!(hold)
    hold.with_lock { hold.destroy! if hold.pending? }
  rescue ActiveRecord::RecordNotFound
    nil
  end

  def sanitize_references!(hold)
    hold.with_lock do
      raise Integrations::GoogleCalendar::EventService::SlotBusy unless hold.pending?

      hold.update!(data: hold.data.merge('params' => sanitized_params(hold), 'resources' => sanitized_resources(hold), 'repair_references' => true))
    end
  end

  def missing_reference?(hold)
    params = hold.data.fetch('params')
    return true if params['contact_id'].present? && !@account.contacts.exists?(id: params['contact_id'])
    return true if params['conversation_id'].present? && !@account.conversations.exists?(display_id: params['conversation_id'])

    resources = hold.data['resources']
    resources && sanitized_resources(hold) != resources
  end

  def sanitized_params(hold)
    params = hold.data.fetch('params')
    safe = params.slice('calendar_id', 'start', 'end', 'idempotency_key')
    safe['contact_id'] = @account.contacts.find_by(id: params['contact_id'])&.id
    safe['conversation_id'] = @account.conversations.find_by(display_id: params['conversation_id'])&.display_id
    safe.merge('description' => nil, 'send_whatsapp_template' => false, 'send_to_contact' => false)
  end

  def sanitized_resources(hold)
    resources = hold.data['resources']&.dup
    return unless resources

    %w[calendar_resource_id calendar_place_id].each do |key|
      resources[key] = nil unless @account.calendar_resources.exists?(id: resources[key])
    end
    ids = resources.values_at('calendar_resource_id', 'calendar_place_id').compact
    service = @account.calendar_services.find_by(id: resources['calendar_service_id'])
    resources['calendar_service_id'] = nil unless service && service.calendar_resources.where(id: ids).count == ids.uniq.size
    resources
  end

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
