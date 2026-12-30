class DataExports::ContactSelection
  OPTION_KEYS = %w[column_names payload label export_format].freeze

  VISIBILITY_OPTION_KEYS = %w[contact_visibility_signature contact_selection_max_id].freeze

  def self.for_export(export)
    new(account: export.account, user: export.initiated_by, options: export.export_options.except(*VISIBILITY_OPTION_KEYS),
        upper_id: export.export_options['contact_selection_max_id'])
  end

  attr_reader :options

  def initialize(account:, user:, options:, upper_id: nil)
    @account = account
    @user = user
    @options = options.with_indifferent_access
    @upper_id = upper_id
  end

  def validate!
    validate_shape!
    validate_selection!
    Contacts::OwnerFeatureGate.validate_surface!(@account, columns: columns, payload: options[:payload])
    contacts.limit(1).load
    self
  rescue CustomExceptions::CustomFilter::InvalidAttribute, CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator, CustomExceptions::CustomFilter::InvalidValue, ActionController::ParameterMissing => e
    raise DataExports::InvalidOptions, e.message
  end

  def columns
    row_builder.headers
  end

  def contacts
    scope = if options[:payload].present?
              Contacts::FilterService.new(@account, @user, options).perform.fetch(:contacts)
            else
              visible = Contacts::PermissionFilterService.new(@account.contacts, @user, @account).perform
                                                         .resolved_contacts(use_crm_v2: @account.feature_enabled?('crm_v2'))
              options[:label].present? ? visible.tagged_with(options[:label], any: true) : visible
            end
    @upper_id ? scope.where(id: ..@upper_id) : scope
  end

  def visibility_signature(upper_id: @upper_id)
    scope = upper_id ? contacts.where(id: ..upper_id) : contacts
    ids = scope.reorder(nil).reselect(:id).distinct.to_sql
    sql = <<~SQL.squish
      SELECT ENCODE(SHA256(CONVERT_TO(COALESCE(STRING_AGG(id::text, ',' ORDER BY id), ''), 'UTF8')), 'hex')
      FROM (#{ids}) contact_export_scope
    SQL
    ApplicationRecord.connection.select_value(sql)
  end

  def format
    options.fetch(:export_format, 'csv')
  end

  private

  def validate_selection!
    invalid_columns = Array(options[:column_names]) - row_builder.available_columns
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.unsupported_columns') if invalid_columns.any?
    return unless options[:label].present? && !@account.labels.exists?(title: options[:label])

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.unavailable_label')
  end

  def row_builder
    @row_builder ||= DataExports::Contacts::Rows.new(account: @account, columns: options[:column_names])
  end

  def validate_shape!
    unknown_keys = options.keys - OPTION_KEYS
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.unsupported_options', options: unknown_keys.join(', ')) if unknown_keys.any?

    validate_columns!
    %i[label export_format].each do |key|
      raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_string', name: key) if options.key?(key) && !options[key].is_a?(String)
    end
    supported = DataExports::TabularWriter::CONTENT_TYPES.key?(format)
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.unsupported_format') unless supported

    validate_filters!
  end

  def validate_columns!
    return unless options.key?(:column_names)
    return if options[:column_names].is_a?(Array) && options[:column_names].all?(String)

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_columns')
  end

  def validate_filters!
    return unless options.key?(:payload)

    DataExports::FilterPayload.new(entity: 'contacts', payload: options[:payload]).validate!
  end
end
