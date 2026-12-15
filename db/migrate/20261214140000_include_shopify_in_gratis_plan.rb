class IncludeShopifyInGratisPlan < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL.squish
      UPDATE plans
      SET feature_keys = feature_keys || '["shopify_integration"]'::jsonb, updated_at = CURRENT_TIMESTAMP
      WHERE slug = 'gratis' AND NOT feature_keys @> '["shopify_integration"]'::jsonb
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE plans
      SET feature_keys = feature_keys - 'shopify_integration', updated_at = CURRENT_TIMESTAMP
      WHERE slug = 'gratis' AND feature_keys @> '["shopify_integration"]'::jsonb
    SQL
  end
end
