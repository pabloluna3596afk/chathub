class PipelineStage < ApplicationRecord
  COLORS = %w[slate blue iris amber teal ruby].freeze
  KINDS = %w[open won lost].freeze
  SYSTEM_KEYS = %w[new in_conversation won lost].freeze
  MAX_OPEN_STAGES = 7

  belongs_to :account
  has_many :opportunities, dependent: :restrict_with_error, inverse_of: :pipeline_stage
  has_many :from_stage_changes, class_name: 'OpportunityStageChange', foreign_key: :from_stage_id,
                                dependent: :nullify, inverse_of: :from_stage
  has_many :to_stage_changes, class_name: 'OpportunityStageChange', foreign_key: :to_stage_id,
                              dependent: :nullify, inverse_of: :to_stage

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :kind, inclusion: { in: KINDS }
  validates :color, inclusion: { in: COLORS }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :stale_after_days, numericality: { only_integer: true, in: 1..90 }, allow_nil: true
  validates :system_key, inclusion: { in: SYSTEM_KEYS }, uniqueness: { scope: :account_id }, allow_nil: true
  validate :open_stage_limit, if: -> { kind == 'open' && (new_record? || will_save_change_to_kind?) }
  validate :terminal_stage_limit, if: -> { %w[won lost].include?(kind) && (new_record? || will_save_change_to_kind?) }

  # Sales already past the limit when it is set or changed only turn amber: they never alert all at once.
  before_save -> { self.stale_alerts_since = Time.current }, if: -> { new_record? || will_save_change_to_stale_after_days? }

  scope :ordered, -> { order(Arel.sql("CASE WHEN kind = 'open' THEN 0 ELSE 1 END"), :position, :id) }

  private

  def open_stage_limit
    return unless account
    return if account.pipeline_stages.where(kind: 'open').where.not(id: id).count < MAX_OPEN_STAGES

    errors.add(:base, "Cannot have more than #{MAX_OPEN_STAGES} open stages")
  end

  def terminal_stage_limit
    return unless account
    return unless account.pipeline_stages.where(kind: kind).where.not(id: id).exists?

    errors.add(:kind, 'can only have one terminal stage per account')
  end
end
