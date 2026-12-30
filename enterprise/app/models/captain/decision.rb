class Captain::Decision < ApplicationRecord
  self.table_name = 'captain_decisions'

  KINDS = %w[
    loop_guard reply resolve handoff completion_signal completion_review close_unanswered nudge reengage reopen
    human_control disengage
  ].freeze
  OUTCOMES = %w[created completed pending confirmed rejected cancelled skipped failed].freeze
  ORIGINS = %w[model rule tool time].freeze
  TRIGGERS = %w[customer_message tool inactivity completion_signal evaluation error reply_limit usage_limit human_action assignment engagement].freeze
  REASON_TEXT_LIMIT = 500
  PAYLOAD_LIMIT = 8.kilobytes

  belongs_to :account
  belongs_to :conversation, class_name: '::Conversation'
  belongs_to :assistant, class_name: 'Captain::Assistant', optional: true
  belongs_to :anchor_message, class_name: '::Message', optional: true
  belongs_to :agent_session, class_name: 'Captain::AgentSession', optional: true
  belongs_to :parent_decision, class_name: 'Captain::Decision', optional: true
  has_many :child_decisions, class_name: 'Captain::Decision', foreign_key: :parent_decision_id, dependent: :nullify, inverse_of: :parent_decision

  validates :version, inclusion: { in: [1] }
  validates :kind, inclusion: { in: KINDS }
  validates :outcome, inclusion: { in: OUTCOMES }
  validates :origin, inclusion: { in: ORIGINS }
  validates :trigger, inclusion: { in: TRIGGERS }
  validates :decision_key, presence: true, length: { maximum: 200 }, uniqueness: { scope: :account_id }
  validates :reason_code, presence: true, length: { maximum: 80 }
  validates :reason_locale, presence: true, length: { maximum: 16 }
  validates :reason_text, length: { maximum: REASON_TEXT_LIMIT }
  validates :occurred_at, presence: true
  validates_with Captain::Decisions::PayloadValidator
  validates_with Captain::Decisions::ReferencesValidator

  before_save :track_anchor_availability, if: :will_save_change_to_anchor_message_id?
  before_destroy :track_anchor_availability
  after_commit :refresh_anchor_availability, on: [:create, :update, :destroy]
  after_rollback { @anchor_availability_before = nil }

  private

  def track_anchor_availability
    anchor_ids = [anchor_message_id_in_database, anchor_message_id].compact.uniq
    other_anchor_ids = self.class.where(anchor_message_id: anchor_ids).where.not(id: id).distinct.pluck(:anchor_message_id)
    @anchor_availability_before ||= {}
    (anchor_ids - other_anchor_ids).each do |message_id|
      next if @anchor_availability_before.key?(message_id)

      @anchor_availability_before[message_id] = persisted? && anchor_message_id_in_database == message_id
    end
  end

  def refresh_anchor_availability
    availability_before = @anchor_availability_before || {}
    @anchor_availability_before = nil
    ::Message.where(id: availability_before.keys).find_each do |message|
      next if message.captain_decision_available? == availability_before.fetch(message.id)

      ActionCableListener.instance.message_updated(
        Events::Base.new('message.updated', Time.current, message: message, previous_changes: {})
      )
    end
  end
end
