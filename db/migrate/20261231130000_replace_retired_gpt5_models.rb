class ReplaceRetiredGpt5Models < ActiveRecord::Migration[7.2]
  # Reuses the idempotent job: account models and CAPTAIN_OPEN_AI_MODEL that point to a retired model
  # move to the default one. Installations with their own endpoint are skipped by the job.
  def up
    Migration::ReplaceRetiredCaptainModelsJob.perform_now
  end

  def down; end
end
