class DataExports::ContactSelection
  OPTION_KEYS = %w[column_names payload label export_format].freeze
  FILTER_KEYS = %w[attribute_key attribute_model filter_operator query_operator custom_attribute_type values timezone].freeze

  attr_reader :options

  def initialize(account:, user:, options:)
    @account = account
    @user = user
    @options = options.with_indifferent_access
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
    return Contacts::FilterService.new(@account, @user, options).perform.fetch(:contacts) if options[:payload].present?

    scope = @account.contacts.resolved_contacts(use_crm_v2: @account.feature_enabled?('crm_v2'))
    options[:label].present? ? scope.tagged_with(options[:label], any: true) : scope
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
    supported = DataExports::Contacts::FileWriter::CONTENT_TYPES.key?(format)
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

    return if options[:payload].is_a?(Array) && options[:payload].all? { |filter| valid_filter?(filter) }

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_filters')
  end

  def valid_filter?(filter)
    filter.is_a?(Hash) && (filter.keys.map(&:to_s) - FILTER_KEYS).empty? &&
      valid_filter_strings?(filter) && valid_filter_values?(filter)
  end

  def valid_filter_strings?(filter)
    return false unless filter['attribute_key'].is_a?(String) && filter['filter_operator'].is_a?(String)

    %w[query_operator attribute_model custom_attribute_type timezone].all? { |key| filter[key].nil? || filter[key].is_a?(String) }
  end

  def valid_filter_values?(filter)
    return false unless filter['values'].is_a?(Array)

    types = string_filter?(filter) ? [String] : [String, Numeric, TrueClass, FalseClass]
    filter['values'].all? do |value|
      types.any? do |type|
        value.is_a?(type)
      end
    end
  end

  def string_filter?(filter)
    @contact_filters ||= YAML.safe_load_file(Rails.root.join('lib/filters/filter_keys.yml')).fetch('contacts')
    data_type = @contact_filters.dig(filter['attribute_key'], 'data_type')
    %w[text text_case_insensitive labels].include?(data_type) || %w[contains does_not_contain].include?(filter['filter_operator'])
  end
end
