class Calendar::ExternalAgendasJob < ApplicationJob
  queue_as :scheduled_jobs

  STUCK_AFTER = 10.minutes

  def perform
    mark_stuck_notices
    CalendarExternalNotice.where(status: 'pending').where('created_at < ?', 1.minute.ago).limit(100).pluck(:id).each do |id|
      Calendar::ExternalNoticeDeliveryJob.perform_later(id)
    end
    CalendarResource.where(kind: 'external', active: true, external_notices_enabled: true, external_daily_agenda: true)
                    .includes(:account, :calendar_connection_calendar).find_each { |resource| schedule_daily(resource) }
  end

  private

  # A notice left in "sending" by a process that died is not resent: whether it reached the person is unknown.
  def mark_stuck_notices
    CalendarExternalNotice.where(status: 'sending').where('updated_at < ?', STUCK_AFTER.ago).find_each do |notice|
      notice.update!(status: 'uncertain', external_error: 'stuck_in_sending')
    end
  end

  def schedule_daily(resource)
    return unless Calendar::ExternalNotices::Scheduler.eligible?(resource)

    now = Time.current.in_time_zone(Integrations::GoogleCalendar::Timezone.for(resource.account))
    return if ((now.hour * 60) + now.min) < resource.external_daily_agenda_minute
    return unless resource.account.calendar_events.kept.where(calendar_resource_id: resource.id).exists?(start_at: now.all_day)

    Calendar::ExternalNotices::Scheduler.agenda(resource, key: "daily:#{now.to_date.iso8601}")
  end
end
