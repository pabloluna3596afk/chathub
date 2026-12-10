class Plans::ExpireAccountFeatureOverridesJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    AccountFeatureOverride.where(expires_at: ..Time.current).find_each(&:destroy!)
  end
end
