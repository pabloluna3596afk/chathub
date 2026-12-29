class CalendarService < ApplicationRecord
  belongs_to :account
  has_many :calendar_service_resources, dependent: :destroy
  has_many :calendar_resources, through: :calendar_service_resources

  enum :selection_mode, { customer_choice: 'customer_choice', first_available: 'first_available' }, prefix: true
  scope :active, -> { where(active: true) }

  validates :name, :selection_mode, presence: true
  validates :duration_minutes, numericality: { only_integer: true, in: 5..240 }
  validates :buffer_minutes, numericality: { only_integer: true, in: 0..240 }
  validates :min_notice_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :booking_window_days, numericality: { only_integer: true, in: 1..365 }

  def future_appointments
    account.calendar_events.kept.where(calendar_service_id: id).where('start_at > ?', Time.current)
  end

  def place_only?
    !calendar_resources.where.not(kind: 'place').exists?
  end

  def booking_place(id, calendars: nil)
    places = calendar_resources.where(kind: 'place')
    permitted = calendars ? places.where(calendar_connection_calendar_id: calendars.select(:id)) : places
    return permitted.active.find(id) if id

    available = permitted.active.order(:id).limit(2).to_a
    raise Integrations::GoogleCalendar::EventService::InvalidRange if available.size > 1 || (available.empty? && places.exists?)

    available.first
  end
end
