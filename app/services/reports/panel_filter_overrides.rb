class Reports::PanelFilterOverrides
  KEYS = (Reports::PanelFilterValidator::KEYS + ['operation']).freeze
  REMOVE_KEYS = %w[attribute_key custom_attribute_type operation].freeze
  OPERATION_KEYS = { 'remove' => REMOVE_KEYS, 'set' => KEYS }.freeze

  def initialize(overrides)
    @overrides = overrides
    return unless overrides.is_a?(Array)

    @overrides = overrides.map { |item| item.is_a?(Hash) ? item.deep_stringify_keys : item }
  end

  def validate!
    errors = []
    unless @overrides.is_a?(Array) && @overrides.size <= SavedReportPanel::MAX_FILTERS
      raise CustomExceptions::InvalidPanelDefinition, [{ path: 'overrides.filters', code: 'invalid_shape' }]
    end

    identities = []
    @overrides.each_with_index do |item, index|
      path = "overrides.filters.#{index}"
      next errors << { path: path, code: 'invalid_shape' } unless valid_shape?(item)

      identity = Reports::PanelFilterValidator.identity(item)
      errors << { path: path, code: 'duplicate_field' } if identities.include?(identity)
      identities << identity
    end
    raise CustomExceptions::InvalidPanelDefinition, errors if errors.any?

    self
  end

  def apply(filters)
    result = filters.deep_dup
    @overrides.each do |item|
      identity = Reports::PanelFilterValidator.identity(item)
      result.reject! { |filter| Reports::PanelFilterValidator.identity(filter.stringify_keys) == identity }
      result << item.except('operation') if item['operation'] == 'set'
    end
    result
  end

  private

  def valid_shape?(item)
    return false unless item.is_a?(Hash) && item['attribute_key'].is_a?(String)
    return false unless Reports::PanelFilterValidator::ENTITIES.key?(item['custom_attribute_type'])

    valid_operation?(item)
  end

  def valid_operation?(item)
    return false unless OPERATION_KEYS.key?(item['operation'])
    return false unless (item.keys - OPERATION_KEYS.fetch(item['operation'])).empty?
    return true if item['operation'] == 'remove'

    item.values_at('filter_operator', 'values').map(&:class) == [String, Array]
  end
end
