class Calendar::ExternalNotices::Scheduler
  def self.capture(event, created: false)
    resource = event.calendar_resource
    return unless eligible?(resource)

    kind = if event.discarded?
             'cancellation'
           else
             (created ? 'booking' : 'reschedule')
           end
    key = "#{event.id}:#{event.external_notice_revision}:#{kind}"
    enqueue(resource, kind, key, event: event)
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
