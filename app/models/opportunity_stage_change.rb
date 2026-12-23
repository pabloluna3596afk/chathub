class OpportunityStageChange < ApplicationRecord
  ACTOR_TYPES = %w[user automation captain system].freeze

  belongs_to :account
  belongs_to :opportunity
  belongs_to :from_stage, class_name: 'PipelineStage', optional: true, inverse_of: :from_stage_changes
  belongs_to :to_stage, class_name: 'PipelineStage', optional: true, inverse_of: :to_stage_changes
  belongs_to :user, optional: true

  validates :actor_type, inclusion: { in: ACTOR_TYPES }
  validate :records_belong_to_account

  private

  def records_belong_to_account
    validate_opportunity_account
    validate_user_account
    validate_stage_accounts
  end

  def validate_opportunity_account
    errors.add(:opportunity, 'must belong to the account') if opportunity && opportunity.account_id != account_id
  end

  def validate_user_account
    return unless user && !user.account_users.exists?(account_id: account_id)

    errors.add(:user, 'must belong to the account')
  end

  def validate_stage_accounts
    return if [from_stage, to_stage].compact.all? { |stage| stage.account_id == account_id }

    errors.add(:base, 'stage must belong to the account')
  end
end
