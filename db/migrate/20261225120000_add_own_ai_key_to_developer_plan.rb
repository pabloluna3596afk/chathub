class AddOwnAiKeyToDeveloperPlan < ActiveRecord::Migration[7.2]
  # The own AI key is a plan feature that only the Developer plan carries.
  # The plan stays inactive and hidden; this only records the entitlement.
  def up
    execute <<~SQL.squish
      UPDATE plans
      SET feature_keys = feature_keys || '["own_ai_key"]'::jsonb, updated_at = CURRENT_TIMESTAMP
      WHERE slug = 'developer' AND NOT feature_keys @> '["own_ai_key"]'::jsonb
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE plans
      SET feature_keys = feature_keys - 'own_ai_key', updated_at = CURRENT_TIMESTAMP
      WHERE feature_keys @> '["own_ai_key"]'::jsonb
    SQL
  end
end
