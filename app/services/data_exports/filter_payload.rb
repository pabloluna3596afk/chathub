class DataExports::FilterPayload
  FILTER_KEYS = %w[attribute_key attribute_model filter_operator query_operator custom_attribute_type values timezone].freeze

  def initialize(entity:, payload:)
    @entity = entity
    @payload = payload
  end

  def validate!
    return self if @payload.is_a?(Array) && @payload.all? { |filter| valid_filter?(filter) }

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_filters')
  end

  private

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
    @filter_definitions ||= YAML.safe_load_file(Rails.root.join('lib/filters/filter_keys.yml')).fetch(@entity)
    data_type = @filter_definitions.dig(filter['attribute_key'], 'data_type')
    %w[text text_case_insensitive labels].include?(data_type) || %w[contains does_not_contain].include?(filter['filter_operator'])
  end
end
