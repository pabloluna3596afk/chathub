class Reports::PanelCalculations
  OPERATORS = %w[add subtract multiply divide].freeze
  MAX_CALCULATIONS = 30
  MAX_DEPTH = 10
  SCOPES = %w[record metric].freeze
  KEYS = %w[id name scope expression].freeze
  NUMERIC_TYPES = %w[number currency percent].freeze
  OPERATOR_METHODS = { 'add' => :+, 'subtract' => :-, 'multiply' => :*, 'divide' => :/ }.freeze
  METRICS = {
    'conversations_count' => 'conversations', 'resolved_count' => 'conversations',
    'contacts_count' => 'contacts', 'writing_contacts' => 'contacts',
    'incoming_messages_count' => 'messages', 'outgoing_messages_count' => 'messages',
    'appointments_count' => 'appointments', 'confirmed_count' => 'appointments'
  }.freeze

  attr_reader :errors

  def initialize(account:, calculations:)
    @fields = Reports::PanelBlockCatalog.new(account: account).attributes.index_by { |field| field[:id] }
    @calculations = calculations
    @errors = []
    @types = {}
  end

  def validate
    unless @calculations.is_a?(Array) && @calculations.size <= MAX_CALCULATIONS
      error(@calculations.is_a?(Array) ? 'calculation_limit' : 'invalid_shape')
      return errors
    end

    @definitions = {}
    @calculations.each { |item| register(item) }
    @definitions.each_key { |id| type(id) } if errors.empty?
    errors
  end

  def type(id, visiting = [])
    return @types[id] if @types.key?(id)
    return error('calculation_cycle') if visiting.include?(id)
    return error('calculation_depth') if visiting.size >= MAX_DEPTH

    item = @definitions[id]
    return error('unavailable_field') unless item

    @types[id] = expression_type(item, visiting + [id])
  end

  def definition(id)
    @definitions.fetch(id)
  end

  def metric_sources(id)
    expression = definition(id).fetch('expression')
    expression.values_at('left', 'right').flat_map do |operand|
      case operand.keys.first
      when 'metric' then [METRICS.fetch(operand['metric'])]
      when 'ref' then metric_sources(operand['ref'])
      when 'aggregate' then ['attributes']
      else []
      end
    end.uniq
  end

  def group_entities(id)
    item = definition(id)
    return [type(id).fetch(:entity)] if item.fetch('scope') == 'record'

    item.fetch('expression').values_at('left', 'right').flat_map do |operand|
      ref = operand['ref'] || operand.dig('aggregate', 'ref')
      next group_entities(ref) if ref
      next [] unless operand.key?('metric')

      [operand.fetch('metric') == 'contacts_count' ? 'contact' : 'conversation']
    end.uniq
  end

  def record_value(id, record)
    expression = definition(id).fetch('expression')
    left, right = %w[left right].map do |key|
      operand = expression.fetch(key)
      if operand.key?('ref')
        record_value(operand['ref'], record)
      elsif operand.key?('attribute_id')
        CustomAttributes::NumericParser.parse(record.custom_attributes[@fields.fetch(operand['attribute_id']).fetch(:key)])
      else
        operand.fetch('value')
      end
    end
    self.class.apply(expression.fetch('operator'), left, right)
  end

  def self.apply(operator, left, right)
    return nil if [left, right].include?(nil)
    return nil if operator == 'divide' && right.zero?

    left = left.to_f if operator == 'divide'
    value = left.public_send(OPERATOR_METHODS.fetch(operator), right)
    value if value.finite?
  end

  private

  def register(item)
    return error('invalid_shape') unless item.is_a?(Hash) && (item.keys - KEYS).empty?
    return error('invalid_shape') unless valid_identity?(item) && valid_name?(item['name'])

    error('duplicate_id') if @definitions.key?(item['id'])
    @definitions[item['id']] = item
  end

  def valid_identity?(item)
    item['id'].is_a?(String) && item['id'].match?(/\A[a-zA-Z0-9_-]{1,64}\z/) && SCOPES.include?(item['scope'])
  end

  def valid_name?(name)
    name.is_a?(String) && name.strip.present? && name.length <= 120
  end

  def expression_type(item, visiting)
    expression = item['expression']
    return error('invalid_shape') unless valid_expression?(expression)

    left, right = %w[left right].map { |key| operand_type(expression[key], item['scope'], visiting) }
    return if [left, right].include?(nil)

    result = result_type(expression['operator'], left, right)
    return unless result
    return error('incompatible_type') if item['scope'] == 'record' && result[:entity].nil?

    result
  end

  def valid_expression?(expression)
    expression.is_a?(Hash) && expression.keys.sort == %w[left operator right] && OPERATORS.include?(expression['operator'])
  end

  def operand_type(operand, scope, visiting)
    return error('invalid_shape') unless operand.is_a?(Hash) && operand.size == 1

    case operand.keys.first
    when 'ref' then reference_type(operand['ref'], scope, visiting)
    when 'value' then constant_type(operand['value'])
    else scope == 'record' ? record_operand_type(operand) : metric_operand_type(operand, visiting)
    end
  end

  def record_operand_type(operand)
    operand.key?('attribute_id') ? attribute_type(operand['attribute_id']) : error('incompatible_type')
  end

  def metric_operand_type(operand, visiting)
    return aggregate_type(operand['aggregate'], visiting) if operand.key?('aggregate')
    return error('unavailable_field') unless METRICS.key?(operand['metric'])

    { entity: nil, unit: 'number' }
  end

  def reference_type(id, scope, visiting)
    item = @definitions[id]
    return error('incompatible_type') unless item && item['scope'] == scope

    type(id, visiting)
  end

  def constant_type(value)
    return error('incompatible_type') unless value.is_a?(Numeric) && value.finite?

    { entity: nil, unit: 'number' }
  end

  def attribute_type(id)
    field = @fields[id]
    return error('incompatible_type') unless field && NUMERIC_TYPES.include?(field[:type])
    return error('incompatible_unit') if field[:type] == 'currency' && field[:unit].blank?

    { entity: field[:entity], unit: field[:unit].presence || field[:type] }
  end

  def aggregate_type(aggregate, visiting)
    return error('invalid_shape') unless aggregate.is_a?(Hash) && aggregate.keys.sort == %w[operation ref]

    result = reference_type(aggregate['ref'], 'record', visiting)
    return unless result

    operations = result[:unit] == 'percent' ? %w[avg min max] : %w[sum avg min max]
    return error('incompatible_type') unless operations.include?(aggregate['operation'])

    result.merge(entity: nil)
  end

  def result_type(operator, left, right)
    entities = [left[:entity], right[:entity]].compact.uniq
    return error('incompatible_type') if entities.size > 1

    units = [left[:unit], right[:unit]]
    unit = result_unit(operator, units)
    return error('incompatible_unit') unless unit

    { entity: entities.first, unit: unit }
  end

  def result_unit(operator, units)
    case operator
    when 'add', 'subtract' then units.first if units.uniq.one?
    when 'multiply' then multiplication_unit(units)
    when 'divide' then division_unit(units)
    end
  end

  def multiplication_unit(units)
    return unless units.include?('number')

    units.find { |value| value != 'number' } || 'number'
  end

  def division_unit(units)
    return 'number' if units.uniq.one?

    units.first if units.last == 'number'
  end

  def error(code)
    errors << { path: 'calculations', code: code }
    nil
  end
end
