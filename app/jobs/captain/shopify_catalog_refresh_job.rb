class Captain::ShopifyCatalogRefreshJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform; end
end

Captain::ShopifyCatalogRefreshJob.prepend_mod_with('Captain::ShopifyCatalogRefreshJob')
