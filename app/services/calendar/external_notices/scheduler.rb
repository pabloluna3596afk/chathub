class Calendar::ExternalNotices::Scheduler
  # `resource_change` is [before, after] when this save changed the person of the appointment.
  def self.capture(event, created: false, resource_change: nil)
    new_for_person = created || resource_change.present?
    notify_previous(event, resource_change.first) if resource_change.present? && !created && resource_change.first
    resource = event.calendar_resource
    return unless eligible?(resource)

    kind = notice_kind(event, new_for_person)
    enqueue(resource, kind, "#{event.id}:#{event.external_notice_revision}:#{kind}", event: event)
  end

  def self.notice_kind(event, new_for_person)
    return 'cancellation' if event.discarded?

    new_for_person ? 'booking' : 'reschedule'
  end

  # The person who had the appointment hears it is no longer theirs, but only if they were told about it
  # (a notice still waiting for them is skipped by the delivery because it is no longer current).
  def self.notify_previous(event, previous_id)
    previous = event.account.calendar_resources.find_by(id: previous_id)
    return unless eligible?(previous)
    return unless previous.external_notices.exists?(calendar_event_id: event.id, kind: %w[booking reschedule], status: %w[sent uncertain])

    enqueue(previous, 'cancellation', "#{event.id}:#{event.external_notice_revision}:moved", event: event)
  end

  def self.eligible?(resource)
    resource&.kind_external? && resource.active? && resource.external_notices_enabled? && module_active?(resource)
  end

  # Nothing is prepared or sent while the account has no Calendars feature or the calendar is paused.
  def self.module_active?(resource)
    resource.account.feature_enabled?('calendar_integration') && resource.calendar_connection_calendar.is_enabled?
  end

  def self.agenda(resource, key:, requested: false)
    enqueue(resource, requested ? 'agenda' : 'daily', key)
  end

  def self.enqueue(resource, kind, key, event: nil)
    notice = resource.external_notices.find_or_create_by!(occurrence_key: key) do |row|
      row.assign_attributes(calendar_event: event, inbox: resource.external_inbox, recipient: resource.phone_number,
                            kind: kind, reply_token: SecureRandom.uuid)
      row.snapshot = Calendar::ExternalNotices::Content.new(row).snapshot
    end
    Calendar::ExternalNoticeDeliveryJob.perform_later(notice.id) if notice.status == 'pending'
    notice
  end
end
