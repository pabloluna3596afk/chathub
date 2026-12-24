class AddStaleAlertsToSalesPipeline < ActiveRecord::Migration[8.0]
  def change
    # Existing stages get the time of this migration, so sales already past their limit do not alert all at once.
    add_column :pipeline_stages, :stale_alerts_since, :datetime, null: false, default: -> { 'CURRENT_TIMESTAMP' }
    add_column :opportunities, :stale_notified_at, :datetime
  end
end
