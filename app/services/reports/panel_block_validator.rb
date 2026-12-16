class Reports::PanelBlockValidator
  KEYS = %w[kind data_source calculation attribute_id operation group color goal format decimals auto_title].freeze

  def initialize(widget:, account:, errors:, path:, calculations:)
    @widget = widget
    @block = widget['block']
    @account = account
    @errors = errors
    @path = "#{path}.block"
    @calculations = calculations
  end

  def validate
    return error('invalid_shape') unless @block.is_a?(Hash)
    return error('unknown_key') if (@block.keys - KEYS).any?

    validate_appearance
    return if @block['kind'] == 'text'

    source = @block['data_source']
    error('unavailable_field') unless source.nil? || (Reports::PanelBlockCatalog::CALCULATIONS.keys + %w[attributes calculated]).include?(source)
    validate_calculation(source)
    validate_group
    validate_dates
  end

  private

  def validate_appearance
    catalog = Reports::PanelBlockCatalog
    error('invalid_value') unless catalog::KINDS.include?(@block['kind']) && catalog::COLORS.include?(@block['color'])
    error('invalid_value') unless [true, false].include?(@block['auto_title'])
    error('invalid_value') unless %w[auto number currency percent].include?(@block['format'])
    error('invalid_value') unless @block['decimals'].is_a?(Integer) && @block['decimals'].between?(0, 4)
    validate_goal
  end

  def validate_goal
    goal = @block['goal']
    return if goal.nil?
    return if goal.is_a?(Numeric) && goal.finite? && goal.positive?

    error('invalid_value')
  end

  def validate_group
    return if @block['group'].nil?

    fields = Reports::PanelBlockCatalog.new(account: @account).attributes.select do |field|
      field[:groupable] && (date_entity != 'contact' || field[:entity] == 'contact')
    end
    groups = available_system_groups + fields.map { |field| "attribute:#{field[:id]}" }
    error('unavailable_field') unless groups.include?(@block['group'])
  end

  def available_system_groups
    groups = Reports::PanelBlockCatalog::GROUPS
    contact = date_entity == 'contact' || (@block['data_source'] == 'calculated' && saved_calculation_type &&
                                         @calculations.group_entities(@block['calculation']).include?('contact'))
    return groups unless contact

    groups -= %w[inbox channel]
    @account.contact_owner_enabled? ? groups : groups - ['agent']
  end

  def validate_calculation(source)
    if source == 'calculated'
      validate_saved_calculation
    elsif source == 'attributes'
      validate_attribute
    elsif @block['calculation']
      error('unavailable_field') unless Reports::PanelBlockCatalog::CALCULATIONS.fetch(source, []).include?(@block['calculation'])
    end
  end

  def saved_calculation_type
    return unless @calculations.errors.empty?

    @calculations.type(@block['calculation']) if @block['calculation']
  end

  def validate_saved_calculation
    return if @block['calculation'].nil?

    result = saved_calculation_type
    return error('unavailable_field') unless result

    scope = @calculations.definition(@block['calculation']).fetch('scope')
    operations = if scope == 'metric'
                   [nil]
                 else
                   Reports::PanelBlockCatalog::OPERATIONS.fetch(result[:unit] == 'percent' ? 'percent' : 'number')
                 end
    error('incompatible_type') unless operations.include?(@block['operation'])
  end

  def validate_attribute
    return if @block['attribute_id'].nil? && @block['operation'].nil?

    field = Reports::PanelBlockCatalog.new(account: @account).attributes.find { |item| item[:id] == @block['attribute_id'] }
    error('unavailable_field') unless field && field[:operations].include?(@block['operation'])
  end

  def date_entity
    case @block['data_source']
    when 'calculated' then saved_calculation_type&.fetch(:entity)
    when 'conversations' then 'conversation'
    when 'contacts' then contact_date_entity
    when 'attributes'
      Reports::PanelBlockCatalog.new(account: @account).attributes.index_by { |field| field[:id] }.dig(@block['attribute_id'], :entity)
    end
  end

  def contact_date_entity
    'contact' if @block['calculation'] == 'contacts_count'
  end

  def validate_dates
    basis = @widget['date_basis']
    return validate_attribute_date if basis == 'attribute' && date_entity

    bases = appointment_dates? ? %w[appointment_start event] : ['event']
    error('incompatible_date') unless bases.include?(basis) && @widget['date_attribute'].blank?
  end

  def appointment_dates?
    return true if @block['data_source'] == 'appointments'
    return false unless @block['data_source'] == 'calculated' && saved_calculation_type
    return false unless @calculations.definition(@block['calculation'])['scope'] == 'metric'

    @calculations.metric_sources(@block['calculation']) == ['appointments']
  end

  def validate_attribute_date
    key = @widget['date_attribute']
    return error('unavailable_field') unless key.is_a?(String) && key.start_with?('ca:')

    Reports::PanelAttributeValidator.new(account: @account, errors: @errors)
                                    .validate(key, date_entity, Reports::PanelCapabilities::DATE_TYPES, @path.sub(/block$/, 'date_attribute'))
  end

  def error(code)
    @errors << { path: @path, code: code }
  end
end
