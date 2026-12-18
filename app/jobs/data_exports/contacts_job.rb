class DataExports::ContactsJob < ApplicationJob
  queue_as :low
  BATCH_SIZE = 1000

  def perform(export, run_id)
    @export = export
    @run_id = run_id
    return unless claim_export

    selection = DataExports::ContactSelection.new(account: export.account, user: export.initiated_by, options: export.export_options).validate!
    contacts = selection.contacts
    contacts = contacts.where(id: ..(contacts.maximum(:id) || 0))
    export.with_lock { export.update!(total_records: contacts.count) if owned? }
    write_export(contacts, selection)
  rescue StandardError => e
    fail_export(e)
    raise
  end

  private

  def claim_export
    @export.with_lock do
      next false unless @export.pending? && @export.active_run_id == @run_id

      if @export.requester_authorized?
        @export.update!(status: :processing, started_at: Time.current)
      else
        @export.update!(status: :failed, completed_at: Time.current,
                        error_message: I18n.t('data_exports.errors.access_revoked', locale: @export.account.locale))
        false
      end
    end
  end

  def write_export(contacts, selection)
    rows = DataExports::Contacts::Rows.new(account: @export.account, columns: selection.columns)
    Tempfile.create(['contacts-export', ".#{selection.format}"]) do |file|
      writer = DataExports::TabularWriter.new(io: file, headers: rows.headers, format: selection.format, sheet_name: 'Contacts',
                                              text_headers: DataExports::Contacts::Rows::TEXT_FORCE_HEADERS)
      contacts.reorder(:id).find_in_batches(batch_size: BATCH_SIZE) do |batch|
        writer.append(rows.for_batch(batch))
        break unless advance_progress(batch.size)
      end
      writer.finish
      filename = ExportFilename.build(account: @export.account, resource: 'contactos', extension: selection.format)
      DataExports::Publication.new(@export, @run_id).publish!(file, filename, writer.content_type) if owned?
    end
  end

  def advance_progress(size)
    @export.with_lock do
      next false unless owned?

      raise Pundit::NotAuthorizedError unless @export.requester_authorized?

      @export.update!(processed_records: @export.processed_records + size)
    end
  end

  def owned?
    @export.owns_run?(@run_id)
  end

  def fail_export(error)
    @export&.with_lock do
      next unless owned?

      key = error.is_a?(Pundit::NotAuthorizedError) ? 'access_revoked' : 'failed'
      @export.update!(status: :failed, completed_at: Time.current,
                      error_message: I18n.t("data_exports.errors.#{key}", locale: @export.account.locale))
    end
  end
end
