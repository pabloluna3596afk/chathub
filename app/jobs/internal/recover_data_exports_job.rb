class Internal::RecoverDataExportsJob < ApplicationJob
  queue_as :housekeeping
  RECOVER_AFTER = 5.minutes
  ABANDON_AFTER = 1.day

  def perform
    DataExport.active.where(updated_at: ..RECOVER_AFTER.ago).in_batches(of: 100) { |batch| recover(batch) }
    DataExports::CleanupJob.enqueue_inactive_runs
    DataExports::NotificationJob.enqueue_pending
    DataExport.where(status: [:completed, :failed], artifacts_expired_at: nil, completed_at: ..DataExport::FILE_RETENTION.ago).find_each do |export|
      DataExports::ExpireJob.perform_later(export.id)
    end
  end

  private

  def recover(batch)
    available = DataExport.transaction do
      batch.lock('FOR UPDATE SKIP LOCKED').to_a.each do |export|
        next if export.updated_at > ABANDON_AFTER.ago

        export.update!(status: :failed, completed_at: Time.current,
                       error_message: I18n.t('data_exports.errors.failed', locale: export.account.locale))
      end
    end
    available.each { |export| enqueue_recovery(export) }
  end

  def enqueue_recovery(export)
    if export.failed?
      DataExports::CleanupJob.perform_later(export.id, export.active_run_id) if export.data_type == 'conversations'
    elsif export.data_type == 'conversations'
      DataExports::ConversationsJob.perform_later(export, export.active_run_id)
    elsif export.pending?
      DataExports::ContactsJob.perform_later(export, export.active_run_id)
    end
  end
end
