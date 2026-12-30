class DataExportSerializer
  FIELDS = %w[id name data_type status processed_records total_records error_message created_at updated_at started_at completed_at
              artifacts_expired_at].freeze
  CONTACT_OPTIONS = %w[column_names label payload export_format].freeze
  CONVERSATION_OPTIONS = %w[columns filters payload list_filters include_message_history export_format].freeze

  def initialize(export, user_context)
    @export = export
    @policy = DataExportPolicy.new(user_context, export)
  end

  def as_json(*)
    permitted = @policy.show?
    public_metadata(permitted).merge(export_options: public_options, file_format: file_format, expires_at: @export.expires_at,
                                     initiated_by: @export.initiated_by&.slice(:id, :name, :email), stalled: @export.stalled?,
                                     can_retry: permitted && @export.retryable?, downloadable: permitted && @export.downloadable?,
                                     can_rerun: permitted && (@export.completed? || @export.failed? || @export.stalled?))
  end

  private

  def public_metadata(permitted)
    fields = permitted ? FIELDS : FIELDS - %w[processed_records total_records]
    @export.slice(*fields)
  end

  def public_options
    @export.export_options.slice(*(@export.data_type == 'contacts' ? CONTACT_OPTIONS : CONVERSATION_OPTIONS))
  end

  def file_format
    options = @export.export_options
    @export.data_type == 'conversations' && options['include_message_history'] ? 'zip' : options.fetch('export_format', 'csv')
  end
end
