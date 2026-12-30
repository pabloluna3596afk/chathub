class OpportunityLostReason < ApplicationRecord
  MAX_ACTIVE_REASONS = 20

  belongs_to :account
  has_many :opportunities, foreign_key: :lost_reason_id, dependent: :nullify, inverse_of: :lost_reason

  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :active_reason_limit, if: -> { archived_at.nil? && (new_record? || will_save_change_to_archived_at?) }

  scope :ordered, -> { order(:position, :id) }
  scope :active, -> { where(archived_at: nil) }

  def archived
    archived_at.present?
  end

  private

  def active_reason_limit
    return unless account
    return if account.opportunity_lost_reasons.active.where.not(id: id).count < MAX_ACTIVE_REASONS

    errors.add(:base, "Cannot have more than #{MAX_ACTIVE_REASONS} active lost reasons")
  end
end
