class DataExports::Conversations::Options
  VERSION = 1
  KEYS = %w[data_type columns filters payload list_filters include_message_history export_format].freeze

  attr_reader :account, :columns, :filters, :payload, :list_filters

  def initialize(account:, options:)
    @account = account
    @options = options.with_indifferent_access
    @columns = @options.fetch('columns', available_columns)
    @filters = @options.fetch('filters', {})
    @payload = @options.fetch('payload', [])
    @list_filters = @options.fetch('list_filters', {})
  end

  def validate!
    unless (@options.keys - KEYS).empty? && @options['data_type'] == 'conversations'
      raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_conversation_options')
    end
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_history') unless [true, false].include?(include_message_history?)
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_columns') unless valid_columns?
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.unsupported_format') unless DataExports::TabularWriter::CONTENT_TYPES.key?(format)

    validate_filters!
    self
  end

  def available_columns
    @available_columns ||= DataExports::Conversations::Rows.new(account: account).available_columns
  end

  def include_message_history?
    @options.fetch('include_message_history', false)
  end

  def format
    @options.fetch('export_format', 'csv')
  end

  def stored_options
    { 'schema_version' => VERSION, 'columns' => columns, 'filters' => filters, 'payload' => payload, 'list_filters' => list_filters,
      'include_message_history' => include_message_history?, 'export_format' => format, 'required_features' => required_features }
  end

  def required_features
    []
  end

  private

  def valid_columns?
    columns.is_a?(Array) && columns.first == 'display_id' && columns.all?(String) && columns.uniq == columns && (columns - available_columns).empty?
  end

  def validate_filters!
    DataExports::Conversations::Filters.new(account, filters).validate!
    DataExports::FilterPayload.new(entity: 'conversations', payload: payload).validate!
    DataExports::Conversations::ListFilters.new(account, list_filters).validate!
    return unless [filters, payload, list_filters].count(&:present?) > 1

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.conflicting_filters')
  end
end

DataExports::Conversations::Options.prepend_mod_with('DataExports::Conversations::Options')
