class CalendarBookingHold < ApplicationRecord
  LIFETIME = 5.minutes

  belongs_to :account
  belongs_to :calendar_connection
  belongs_to :actor, polymorphic: true, optional: true
  validate :ownership

  scope :due, -> { where('expires_at <= ?', Time.current).order(:expires_at, :id) }

  def self.overlapping(account_id:, calendar_ids:, first:, last:)
    where(account_id: account_id).where('calendar_ids && ARRAY[?]::text[]', calendar_ids)
                                 .where('start_at < ? AND end_at > ?', last, first)
  end

  def self.reserve!(attributes)
    transaction do
      CalendarConnectionCalendar.where(account_id: attributes.fetch(:account).id, external_id: attributes.fetch(:calendar_ids))
                                .order(:id).lock.load
      conflicts = overlapping(account_id: attributes.fetch(:account).id, calendar_ids: attributes.fetch(:calendar_ids),
                              first: attributes.fetch(:start_at), last: attributes.fetch(:end_at))
      raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'resource_busy') if conflicts.exists?

      yield
      create!(attributes.merge(expires_at: Time.current + LIFETIME))
    end
  rescue ActiveRecord::RecordNotUnique
    raise Integrations::GoogleCalendar::EventService::SlotBusy.new(reason: 'in_progress')
  end

  private

  def ownership
    errors.add(:calendar_connection, :invalid) if calendar_connection && calendar_connection.account_id != account_id
    return unless actor
    return if actor.is_a?(User) ? account.account_users.exists?(user_id: actor.id) : actor.account_id == account_id

    errors.add(:actor, :invalid)
  end
end
