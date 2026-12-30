class CalendarResource < ApplicationRecord
  belongs_to :account
  belongs_to :calendar_connection_calendar
  belongs_to :user, optional: true
  has_many :calendar_service_resources, dependent: :destroy
  has_many :calendar_services, through: :calendar_service_resources

  enum :kind, { team: 'team', external: 'external', place: 'place' }, prefix: true
  scope :active, -> { where(active: true) }

  validates :name, :kind, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :phone_number, format: { with: /\A\+[1-9]\d{6,14}\z/ }, allow_blank: true
  validate :ownership
  validate :enabled_calendar
  validate :team_membership
  validate :preserve_booked_calendar

  def future_appointments
    appointments.kept.where('start_at > ?', Time.current)
  end

  def appointments
    account.calendar_events.where('calendar_resource_id = :id OR calendar_place_id = :id', id: id)
  end

  private

  def preserve_booked_calendar
    return if new_record?
    return unless will_save_change_to_calendar_connection_calendar_id? || changes_resource_category?
    return unless appointments.exists?

    errors.add(:calendar_connection_calendar, :invalid)
  end

  def changes_resource_category?
    will_save_change_to_kind? && [kind, kind_in_database].include?('place')
  end

  def ownership
    calendar = calendar_connection_calendar
    errors.add(:calendar_connection_calendar, :invalid) if calendar && calendar.account_id != account_id
  end

  def enabled_calendar
    return unless calendar_activation_changed?

    calendar = calendar_connection_calendar
    return if calendar&.calendar_connection&.is_active? && (new_record? || calendar.is_enabled?)

    errors.add(:calendar_connection_calendar, :invalid)
  end

  def calendar_activation_changed?
    new_record? || will_save_change_to_calendar_connection_calendar_id? || (will_save_change_to_active? && active?)
  end

  def team_membership
    return unless user_id
    return if kind_team? && account.account_users.exists?(user_id: user_id)

    errors.add(:user, :invalid)
  end
end
