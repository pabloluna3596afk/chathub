class CalendarExternalNotice < ApplicationRecord
  belongs_to :calendar_resource
  belongs_to :calendar_event, optional: true
  belongs_to :inbox

  validates :recipient, :kind, :occurrence_key, :reply_token, presence: true
  validates :kind, inclusion: { in: %w[booking reschedule cancellation daily agenda] }
  validates :status, inclusion: { in: %w[pending sending sent failed skipped uncertain] }
  validate :ownership
  after_update_commit :notify_unlinked_decline

  def current?
    event = calendar_event
    return current_agenda? unless event
    return false if event.end_at <= Time.current

    event.calendar_resource_id == calendar_resource_id ? current_for_owner?(event) : (kind == 'cancellation')
  end

  def outgoing_content = snapshot.fetch('body')
  def content_type = snapshot.fetch('items', []).any? ? 'input_select' : 'text'
  def content_attributes = { 'items' => snapshot.fetch('items', []) }
  def additional_attributes = {}
  def attachments = []

  private

  def current_for_owner?(event)
    return false unless snapshot.fetch('revision') == event.external_notice_revision

    kind == 'cancellation' ? event.discarded? : !event.discarded?
  end

  def current_agenda?
    return false if kind == 'daily' && !calendar_resource.external_daily_agenda?

    zone = Integrations::GoogleCalendar::Timezone.for(calendar_resource.account)
    snapshot.dig('values', 'date') == Time.current.in_time_zone(zone).strftime('%d/%m/%Y') &&
      snapshot == Calendar::ExternalNotices::Content.new(self).snapshot
  end

  def notify_unlinked_decline
    return unless saved_change_to_answer? && answer == 'decline'
    return if calendar_event.conversation_id

    AdministratorNotifications::CalendarNotificationMailer.with(account: calendar_resource.account).external_declined(self).deliver_later
  end

  def ownership
    owner = calendar_resource&.account_id
    errors.add(:inbox, :invalid) unless inbox&.account_id == owner
    errors.add(:calendar_event, :invalid) if calendar_event && calendar_event.account_id != owner
  end
end
