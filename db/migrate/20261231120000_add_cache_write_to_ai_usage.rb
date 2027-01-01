class AddCacheWriteToAiUsage < ActiveRecord::Migration[7.2]
  # Both changes only touch the catalog, so they stay metadata-only on PostgreSQL:
  # a constant default never rewrites ai_usage_events, and a nullable column needs no default.
  def change
    add_column :ai_usage_events, :cache_write_input_tokens, :integer, default: 0, null: false
    add_column :ai_model_prices, :cache_write_input_per_million, :decimal, precision: 12, scale: 8
  end
end
