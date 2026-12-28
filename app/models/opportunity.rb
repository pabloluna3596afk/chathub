class Opportunity < ApplicationRecord
  include Opportunities::Ordering
  STATUSES = %w[open won lost].freeze
  SOURCES = %w[manual organic ad campaign repeat import].freeze
  MAX_AMOUNT = 9_999_999.99

  belongs_to :account
  belongs_to :contact, inverse_of: :opportunities
  belongs_to :pipeline_stage, inverse_of: :opportunities
  belongs_to :assignee, class_name: 'User', optional: true
  belongs_to :conversation, optional: true
  belongs_to :inbox, optional: true
  belongs_to :lost_reason, class_name: 'OpportunityLostReason', optional: true, inverse_of: :opportunities
  has_many :stage_changes, class_name: 'OpportunityStageChange', dependent: :delete_all
  has_many :notifications, as: :primary_actor, dependent: :destroy_async
  has_many :secondary_notifications, as: :secondary_actor, class_name: 'Notification', dependent: :destroy_async

  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: SOURCES }
  validates :currency, inclusion: { in: ['USD'] }
  validates :amount, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: MAX_AMOUNT }, allow_nil: true
  validates :lost_note, length: { maximum: 280 }, allow_nil: true
  validates :lost_reason, presence: true, if: -> { status == 'lost' }
  validate :associations_belong_to_account
  validate :stage_matches_status

  after_destroy_commit :dispatch_destroy_event

  STALE_AT_SQL = "opportunities.stage_entered_at + pipeline_stages.stale_after_days * INTERVAL '1 day'".freeze

  scope :open, -> { where(status: 'open') }
  # Only alert recent crossings after the stage's cutoff, once per stay.
  scope :stale_alert_due, lambda {
    open.joins(:pipeline_stage)
        .where("#{STALE_AT_SQL} <= ?", Time.current)
        .where("#{STALE_AT_SQL} > GREATEST(pipeline_stages.stale_alerts_since, ?)", 1.day.ago)
        .where('opportunities.stale_notified_at IS NULL OR opportunities.stale_notified_at < opportunities.stage_entered_at')
  }

  def days_in_stage
    ((Time.current - stage_entered_at) / 1.day).floor
  end

  def stale?
    status == 'open' && pipeline_stage.stale_after_days.present? && days_in_stage >= pipeline_stage.stale_after_days
  end

  # Shaped like a conversation, which is what every reader of notifications expects. The id is empty on purpose:
  # clients that only know conversations, like the mobile app, must not open one that happens to share the number.
  def push_event_data
    { id: nil, inbox_id: inbox_id, contact_id: contact_id, labels: [], additional_attributes: {}, custom_attributes: {},
      meta: { sender: contact.push_event_data, assignee: assignee&.push_event_data } }
  end

  private

  def dispatch_destroy_event
    return unless account.feature_enabled?('sales_pipeline')

    Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_DELETED, Time.current, opportunity: self, account: account)
  end

  def associations_belong_to_account
    validate_related_records_account
    validate_conversation_contact
    validate_assignee_membership
  end

  def validate_related_records_account
    { contact: contact, pipeline_stage: pipeline_stage, conversation: conversation, lost_reason: lost_reason }.each do |name, record|
      errors.add(name, 'must belong to the opportunity account') if record && record.account_id != account_id
    end
  end

  def validate_conversation_contact
    return unless conversation && contact && conversation.contact_id != contact_id

    errors.add(:conversation, 'must belong to the opportunity contact')
  end

  def validate_assignee_membership
    return unless assignee && !assignee.account_users.exists?(account_id: account_id)

    errors.add(:assignee, 'must belong to the opportunity account')
  end

  def stage_matches_status
    return unless pipeline_stage
    return if pipeline_stage.kind == status

    errors.add(:pipeline_stage, 'must match opportunity status')
  end
end
