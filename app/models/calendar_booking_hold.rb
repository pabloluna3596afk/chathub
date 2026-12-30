class CalendarBookingHold < ApplicationRecord
  LIFETIME = 5.minutes
  ABANDONED_RETENTION = 24.hours
  MAX_RETRY_DELAY = 1.hour

  enum :state, { pending: 'pending', abandoned: 'abandoned', finalizing: 'finalizing' }

  belongs_to :account
  belongs_to :calendar_connection
  belongs_to :actor, polymorphic: true, optional: true
  validate :ownership
  validate :actor_ownership, if: :actor_reference_changed?

  scope :due, -> { where('expires_at <= ?', Time.current).order(:expires_at, :id) }

  def self.overlapping(account_id:, calendar_ids:, first:, last:)
    pending.where(account_id: account_id).where('calendar_ids && ARRAY[?]::text[]', calendar_ids)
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

  def abandon!
    with_lock do
      return unless pending?

      update!(state: 'abandoned', abandoned_at: Time.current, expires_at: Time.current + LIFETIME,
              data: data.slice('operation'))
    end
  end

  def postpone!
    with_lock do
      attempts = retry_count + 1
      delay = [LIFETIME * (2**[attempts - 1, 4].min), MAX_RETRY_DELAY].min
      update!(retry_count: attempts, expires_at: Time.current + delay)
    end
  end

  private

  def ownership
    errors.add(:calendar_connection, :invalid) if calendar_connection && calendar_connection.account_id != account_id
  end

  def actor_ownership
    return unless actor
    return if actor.is_a?(User) ? account.account_users.exists?(user_id: actor.id) : actor.account_id == account_id

    errors.add(:actor, :invalid)
  end

  def actor_reference_changed?
    new_record? || will_save_change_to_actor_id? || will_save_change_to_actor_type? || will_save_change_to_account_id?
  end
end
