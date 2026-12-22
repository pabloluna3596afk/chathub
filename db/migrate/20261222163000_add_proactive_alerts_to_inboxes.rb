class AddProactiveAlertsToInboxes < ActiveRecord::Migration[8.0]
  def change
    add_column :inboxes, :proactive_alerts, :jsonb, default: {}, null: false
  end
end
