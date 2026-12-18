class DataExports::Publication
  def initialize(export, run_id)
    @export = export
    @run_id = run_id
  end

  def publish!(io, filename, content_type)
    return false unless authorized_owner?

    raise ArgumentError, 'Exports require private storage.' unless DataExports::Storage.private?(ActiveStorage::Blob.service)

    key = ActiveStorage::Blob.generate_unique_secure_token
    # A killed uploader can leave a blob without an attachment; retain its key for cleanup.
    DataExports::UnattachedFileJob.set(wait: 1.day).perform_later(@export.id, @run_id, key)
    blob = ActiveStorage::Blob.create_and_upload!(key: key, io: io, filename: filename, content_type: content_type, identify: false)
    attach!(blob)
  ensure
    DataExports::UnattachedFileJob.perform_later(@export.id, @run_id, key) if blob && !blob.attachments.exists?
  end

  private

  def attach!(blob)
    @export.with_lock do
      next false unless authorized_owner?

      @export.export_file.attach(blob)
      @export.update!(status: :completed, completed_at: Time.current, total_records: @export.processed_records)
      ActiveRecord.after_all_transactions_commit do
        DataExports::ExpireJob.set(wait_until: @export.expires_at).perform_later(@export.id)
        DataExports::NotificationJob.perform_later(@export)
        broadcast_completion
      end
      true
    end
  end

  def authorized_owner?
    return false unless @export.reload.owns_run?(@run_id)

    raise Pundit::NotAuthorizedError unless @export.requester_authorized?

    true
  end

  def broadcast_completion
    ActionCableBroadcastJob.perform_later(
      [@export.initiated_by.pubsub_token], 'export.completed',
      { account_id: @export.account_id, resource: @export.data_type, data_export_id: @export.id,
        format: File.extname(@export.export_file.filename.to_s).delete_prefix('.'), download_url: DataExports::DownloadUrl.call(@export) }
    )
  end
end
