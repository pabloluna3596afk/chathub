class BackfillAiModelCacheWritePrices < ActiveRecord::Migration[7.2]
  # Data only: fills the new cache-write price and the official price of known models whose
  # row is still all zeros. Prices a person already set are never changed. Past costs are not recalculated.
  def up
    AiModelPrices::DefaultsBackfill.new.perform
  end

  def down
    # Nothing to undo: removing the column in the previous migration drops the new values,
    # and the prices of rows that were all zeros stay as a correction.
  end
end
