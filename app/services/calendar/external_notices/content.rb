class Calendar::ExternalNotices::Content
  def initialize(notice)
    @notice = notice
    @resource = notice.calendar_resource
    @account = @resource.account
    @zone = Integrations::GoogleCalendar::Timezone.for(@account)
  end

  def snapshot
    values = event_values
    { 'body' => body(values), 'values' => values.stringify_keys, 'items' => items,
      'start' => @notice.calendar_event&.start_at&.iso8601(6), 'end' => @notice.calendar_event&.end_at&.iso8601(6),
      'revision' => @notice.calendar_event&.external_notice_revision }
  end

  private

  def text(key, **values) = Calendar::ExternalNotices::Templates.text(key, @account, **values)

  def event_values
    event = @notice.calendar_event
    time = event ? event.start_at.in_time_zone(@zone) : @zone.now
    values = { name: @resource.name, appointment: event ? appointment_label(event) : '', date: time.strftime('%d/%m/%Y'),
               time: time.strftime('%H:%M') }
    values[:state] = text("state_#{@notice.kind}") if %w[reschedule cancellation].include?(@notice.kind)
    return values unless %w[daily agenda].include?(@notice.kind)

    first = agenda_events.first
    values.merge(count: agenda_events.count, time: first ? first.start_at.in_time_zone(@zone).strftime('%H:%M') : '—')
  end

  def agenda_events
    @agenda_events ||= @resource.account.calendar_events.kept.where(calendar_resource_id: @resource.id)
                                .where(start_at: @zone.now.all_day).includes(:contact, :calendar_service).order(:start_at)
  end

  def appointment_label(event)
    service = event.calendar_service&.name || event.summary
    [service, event.contact&.name.presence].compact.join(' · ')
  end

  def body(values)
    return text(@notice.kind, **values) unless @notice.kind == 'agenda'

    lines = agenda_events.limit(30).map do |event|
      "#{event.start_at.in_time_zone(@zone).strftime('%H:%M')} · #{appointment_label(event).truncate(90)}"
    end
    [text('agenda', date: values[:date], timezone: @zone.tzinfo.name), *(lines.presence || [text('empty')])].join("\n")
  end

  def items
    Calendar::ExternalNotices::Templates.actions(@notice.kind).map do |action|
      { 'title' => text(action), 'value' => "calendar-external:#{@notice.reply_token}:#{action}" }
    end
  end
end
