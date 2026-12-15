class AccountFeatureOverride < ApplicationRecord
  belongs_to :account
  belongs_to :created_by, class_name: 'User'

  validates :feature_key, inclusion: { in: Plan::ACCOUNT_FEATURES_BY_KEY.keys }, uniqueness: { scope: :account_id }
  validates :reason, presence: true
  validates :enabled, inclusion: { in: [true, false] }
  validates :expires_at,
            presence: { message: :future_expiration },
            comparison: { greater_than: -> { Time.current }, message: :future_expiration, allow_nil: true },
            if: -> { new_record? || will_save_change_to_expires_at? }

  validate :contact_owner_plan_eligibility

  after_commit :sync_account_features

  scope :current, -> { where('expires_at IS NULL OR expires_at > ?', Time.current) }

  private

  def contact_owner_plan_eligibility
    return unless feature_key == 'contact_owner' && enabled? && !account.contact_owner_in_plan?

    errors.add(:enabled, I18n.t('contact_owner.plan_required'))
  end

  def sync_account_features
    account.reset_feature_override_cache!
    Plans::AccountFeatureSync.call(account) if account.persisted? && account.plan_id.present?
  end
end
