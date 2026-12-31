class Calendar::ExternalAgendasJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    CalendarExternalNotice.where(status: 'pending').where('created_at < ?', 1.minute.ago).limit(100).pluck(:id).each do |id|
      Calendar::ExternalNoticeDeliveryJob.perform_later(id)
    end
    CalendarResource.where(kind: 'external', active: true, external_notices_enabled: true, external_daily_agenda: true)
                    .includes(:account, :calendar_connection_calendar).find_each do |resource|
      next unless Calendar::ExternalNotices::Scheduler.eligible?(resource)

      now = Time.current.in_time_zone(Integrations::GoogleCalendar::Timezone.for(resource.account))
      next if ((now.hour * 60) + now.min) < resource.external_daily_agenda_minute

      Calendar::ExternalNotices::Scheduler.agenda(resource, key: "daily:#{now.to_date.iso8601}")
    end
  end
end
