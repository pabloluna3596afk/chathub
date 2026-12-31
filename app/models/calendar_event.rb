# == Schema Information
#
# Table name: calendar_events
#
#  id                     :bigint           not null, primary key
#  appointment_status     :string           default("none"), not null
#  bot_followup_policy    :jsonb            not null
#  end_at                 :datetime
#  etag                   :string
#  external_calendar_id   :string           not null
#  google_event_id        :string           not null
#  html_link              :string
#  start_at               :datetime
#  summary                :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#  calendar_connection_id :bigint           not null
#  contact_id             :bigint
#  conversation_id        :bigint
#  created_by_id          :bigint
#  updated_by_id          :bigint
#  idempotency_key        :string
#  invitation_status      :string
#
class CalendarEvent < ApplicationRecord
  APPOINTMENT_STATUSES = %w[none pending_confirmation confirmed cancelled rescheduled].freeze
  BOOKING_SOURCES = %w[manual ai].freeze
  CUSTOMER_REMINDER_LEAD_TIME = 24.hours
  CUSTOMER_REMINDER_PENDING_STATUSES = [nil, 'no_template', 'retry_1', 'retry_2'].freeze
  INVITATION_STATUSES = %w[needs_action accepted declined tentative].freeze

  belongs_to :account
  belongs_to :calendar_service, optional: true
  belongs_to :calendar_resource, optional: true
  belongs_to :calendar_place, class_name: 'CalendarResource', optional: true
  validate :booking_resource_ownership
  validate :booking_resource_kinds
  validates :duration_minutes, numericality: { only_integer: true, in: 5..240 }, if: :calendar_service_id?
  validates :buffer_minutes, numericality: { only_integer: true, in: 0..240 }, if: :calendar_service_id?
  belongs_to :calendar_connection
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :updated_by, class_name: 'User', optional: true
  belongs_to :deleted_by, class_name: 'User', optional: true
  belongs_to :contact, optional: true
  belongs_to :conversation, optional: true
  has_many :activities, class_name: 'CalendarEventActivity', dependent: :destroy
  has_many :external_notices, class_name: 'CalendarExternalNotice', dependent: :destroy

  validates :external_calendar_id, presence: true
  validates :google_event_id, presence: true
  validates :google_event_id, uniqueness: { scope: :calendar_connection_id }
  validates :idempotency_key, uniqueness: { scope: :account_id }, allow_nil: true
  validates :appointment_status, inclusion: { in: APPOINTMENT_STATUSES }
  validates :booking_source, inclusion: { in: BOOKING_SOURCES }
  validates :invitation_status, inclusion: { in: INVITATION_STATUSES }, allow_nil: true

  scope :kept, -> { where(deleted_at: nil).where.not(appointment_status: 'cancelled') }

  scope :customer_reminder_pending, lambda {
    kept.where(customer_reminder_sent_at: nil, customer_reminder_status: CUSTOMER_REMINDER_PENDING_STATUSES)
        .where.not(booking_source: 'ai').where.not(conversation_id: nil)
  }

  before_save :reset_customer_reminder, if: :will_save_change_to_start_at?
  before_save :advance_external_notice_revision
  before_update :release_booking_key_on_move
  after_commit :enqueue_opportunity_stage_update, on: :create
  after_commit :broadcast_appointment_change, on: [:create, :update, :destroy]
  after_commit :enqueue_appointment_attributes_update, on: [:create, :update, :destroy]
  after_commit :enqueue_external_notice, on: [:create, :update]

  def discarded?
    deleted_at.present? || appointment_status == 'cancelled'
  end

  def ai_booked?
    booking_source == 'ai'
  end

  def booking_actor_for(actor)
    return {} unless actor.is_a?(User)

    { type: 'user', id: actor.id, name: actor.name, thumbnail: actor.avatar_url }
  end

  def capture_booking_actor(actor, creating:)
    self.booking_actor = booking_actor_for(actor) if creating && new_record?
  end

  private

  def enqueue_external_notice
    return unless previous_changes.key?('external_notice_revision')

    Calendar::ExternalNotices::Scheduler.capture(self, created: previous_changes.key?('id'),
                                                       resource_change: previous_changes['calendar_resource_id'])
  end

  def advance_external_notice_revision
    fields = %w[start_at end_at deleted_at calendar_resource_id contact_id conversation_id]
    changed = new_record? || changes_to_save.keys.intersect?(fields) ||
              (will_save_change_to_appointment_status? && discarded?)
    self.external_notice_revision += 1 if changed
  end

  def booking_resource_ownership
    [:calendar_service, :calendar_resource, :calendar_place].each do |relation|
      errors.add(relation, :invalid) if public_send(relation) && public_send(relation).account_id != account_id
    end
    validate_service_membership if booking_references_changed?
  end

  def booking_resource_kinds
    errors.add(:calendar_resource, :invalid) if calendar_resource&.kind_place?
    errors.add(:calendar_place, :invalid) if calendar_place && !calendar_place.kind_place?
  end

  def booking_references_changed?
    new_record? || will_save_change_to_calendar_service_id? || will_save_change_to_calendar_resource_id? || will_save_change_to_calendar_place_id?
  end

  def validate_service_membership
    return unless calendar_service

    [calendar_resource, calendar_place].compact.each do |resource|
      errors.add(:calendar_service, :invalid) unless calendar_service.calendar_resources.exists?(id: resource.id)
    end
  end

  def enqueue_opportunity_stage_update
    return unless account.feature_enabled?('sales_pipeline') && account.pipeline_stages.exists?

    Opportunities::AppointmentStageJob.perform_later(id)
  end

  def reset_customer_reminder
    return if customer_reminder_status == 'skipped_opt_out'

    self.customer_reminder_sent_at = nil
    self.customer_reminder_status = nil
    return unless account.customer_reminders_enabled == true && !ai_booked?

    self.customer_reminder_status = 'skipped_too_close' if start_at && start_at < Time.current + CUSTOMER_REMINDER_LEAD_TIME
  end

  # A key belongs to the booked interval. Moving (locally or through Google sync) releases it;
  # the moved event keeps its identity, while a new booking of the old interval gets a new event.
  def release_booking_key_on_move
    self.idempotency_key = nil if will_save_change_to_start_at? || will_save_change_to_end_at?
  end

  def broadcast_appointment_change
    # Google reads may change only etag/updated_at; never turn a read into a reload loop.
    fields = %w[contact_id conversation_id start_at end_at summary appointment_status invitation_status deleted_at created_by_id booking_source]
    return unless destroyed? || previous_changes.keys.intersect?(fields)

    contact_ids = [contact_id, previous_changes.dig('contact_id', 0)].compact.uniq
    return if contact_ids.empty?

    ActionCableBroadcastJob.perform_later(
      ["account_#{account_id}"], 'calendar.events_changed', { account_id: account_id, contact_ids: contact_ids }
    )
  end

  def enqueue_appointment_attributes_update
    fields = %w[contact_id start_at summary appointment_status deleted_at]
    return unless destroyed? || previous_changes.keys.intersect?(fields)

    contact_ids = [contact_id, previous_changes.dig('contact_id', 0)].compact.uniq
    contact_ids.each { |id| Calendar::AppointmentAttributes::UpdateJob.perform_later(account_id, id) }
    enqueue_appointment_start_refresh
  end

  # "Next appointment" becomes "last appointment" when it starts: refresh the contact right after that moment.
  def enqueue_appointment_start_refresh
    return if destroyed? || contact_id.blank? || discarded? || start_at.blank? || start_at <= Time.current

    Calendar::AppointmentAttributes::UpdateJob.set(wait_until: start_at + 1.minute).perform_later(account_id, contact_id)
  end
end

CalendarEvent.prepend_mod_with('CalendarEvent')
