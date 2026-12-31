class CalendarResource < ApplicationRecord
  belongs_to :account
  belongs_to :calendar_connection_calendar
  belongs_to :user, optional: true
  belongs_to :external_inbox, class_name: 'Inbox', optional: true
  has_many :external_notices, class_name: 'CalendarExternalNotice', dependent: :destroy
  has_many :calendar_service_resources, dependent: :destroy
  has_many :calendar_services, through: :calendar_service_resources

  enum :kind, { team: 'team', external: 'external', place: 'place' }, prefix: true
  scope :active, -> { where(active: true) }

  validates :name, :kind, presence: true
  validates :external_daily_agenda_minute, numericality: { only_integer: true, in: 0..1439 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :phone_number, format: { with: /\A\+[1-9]\d{6,14}\z/ }, allow_blank: true
  validates :phone_number, uniqueness: { scope: :external_inbox_id, conditions: -> { where(external_notices_enabled: true) } },
                           if: :external_notices_enabled?
  validate :ownership
  validate :enabled_calendar
  validate :team_membership
  validate :preserve_booked_calendar
  validate :external_notice_destination
  before_save :reset_external_notice_window

  def future_appointments
    appointments.kept.where('start_at > ?', Time.current)
  end

  def appointments
    account.calendar_events.where('calendar_resource_id = :id OR calendar_place_id = :id', id: id)
  end

  private

  def external_notice_destination
    errors.add(:external_inbox, :invalid) if external_inbox && external_inbox.account_id != account_id
    return unless external_notices_enabled?

    valid = kind_external? && phone_number.present? && external_whatsapp_inbox?
    errors.add(:external_inbox, :invalid) unless valid
  end

  def external_whatsapp_inbox?
    channel = external_inbox&.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud'
  end

  def reset_external_notice_window
    self.external_last_incoming_at = nil if will_save_change_to_external_inbox_id? || will_save_change_to_phone_number?
  end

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
