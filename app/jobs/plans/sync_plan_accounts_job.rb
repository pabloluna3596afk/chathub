class Plans::SyncPlanAccountsJob < ApplicationJob
  queue_as :low

  def perform(plan_id, allow_empty: false)
    plan = Plan.find(plan_id)
    if plan.feature_keys.blank? && !allow_empty
      Rails.logger.warn("Plan account sync skipped plan=#{plan.id} slug=#{plan.slug}: plan has no features")
      return
    end

    plan.accounts.find_each { |account| Plans::AccountFeatureSync.call(account, allow_empty: allow_empty) }
  end
end
