class Reports::PanelDefinitionValidator
  KEYS = %w[schema_version timezone name description favorite business_hours date_preset custom_since custom_until
            date_attribute filters widgets].freeze
  BOOLEAN_VALUES = [true, false].freeze
  CALENDAR_TIMESTAMP_RANGE = (Time.utc(1, 1, 1).to_i...Time.utc(10_000, 1, 1).to_i).freeze
  WIDGET_KEYS = %w[
    id type title size source metric aggregation_op aggregation_entity aggregation_field aggregation_group_field
    scope_type scope_id chart_kind group_by table_kind columns column_aggregations pivot sort top_n column_formats measure_display
    filter_scope filters date_preset custom_since custom_until date_basis date_attribute block
  ].freeze
  STRING_FIELDS = %w[id type title size source metric aggregation_op aggregation_entity aggregation_field aggregation_group_field
                     scope_type chart_kind group_by table_kind date_basis date_attribute filter_scope].freeze

  attr_reader :errors

  def initialize(definition:, account:, user:)
    @definition = definition.is_a?(Hash) ? definition.deep_stringify_keys : definition
    @account = account
    @user = user
    @errors = []
    @filter_validator = Reports::PanelFilterValidator.new(account: account, user: user, errors: errors)
    @attribute_validator = Reports::PanelAttributeValidator.new(account: account, errors: errors)
  end

  def validate!(preview: false, creating: false)
    validate(preview: preview, creating: creating)
    raise CustomExceptions::InvalidPanelDefinition, errors if errors.any?

    @definition
  end

  def validate(preview: false, creating: false)
    errors.clear
    return error('definition', 'invalid_shape') unless @definition.is_a?(Hash)

    validate_panel(preview, creating)
    @filter_validator.validate(@definition['filters'], path: 'filters')
    validate_widgets
    errors
  end

  private

  def validate_panel(preview, creating)
    error('definition', 'unknown_key') if (@definition.keys - KEYS).any?
    version = @definition['schema_version']
    error('schema_version', 'unsupported_version') unless version.is_a?(Integer) && version == 2
    validate_name(preview)
    validate_panel_types
    validate_timezone
    validate_range(@definition, '')
    error('widgets', 'panel_limit') if creating && @account.saved_report_panels.count >= SavedReportPanel::MAX_PER_ACCOUNT
  end

  def validate_name(preview)
    name = @definition['name']
    return if preview && name.nil?
    return if name.is_a?(String) && name.length <= 120 && (preview || name.strip.present?)

    error('name', 'invalid_name')
  end

  def validate_panel_types
    %w[favorite business_hours].each do |key|
      error(key, 'invalid_value') if @definition.key?(key) && BOOLEAN_VALUES.exclude?(@definition[key])
    end
    error('description', 'invalid_value') if @definition['description'] && !@definition['description'].is_a?(String)
    error('date_attribute', 'inactive_date') if @definition['date_attribute'].present?
  end

  def validate_timezone
    value = @definition['timezone']
    return error('timezone', 'invalid_timezone') unless value.is_a?(String)

    TZInfo::Timezone.get(value)
  rescue TZInfo::InvalidTimezoneIdentifier
    error('timezone', 'invalid_timezone')
  end

  def validate_range(definition, prefix)
    preset = definition['date_preset']
    return error("#{prefix}date_preset", 'invalid_value') unless SavedReportPanel::DATE_PRESETS.include?(preset)

    values = definition.values_at('custom_since', 'custom_until')
    return validate_custom_range(values, prefix) if preset == 'custom'

    error("#{prefix}date_preset", 'inactive_range') if values.any?
  end

  def validate_custom_range(values, prefix)
    valid_timestamps = values.all?(Integer) && values.all?(CALENDAR_TIMESTAMP_RANGE)
    return error("#{prefix}custom_since", 'invalid_range') unless valid_timestamps
    return error("#{prefix}custom_until", 'reversed_range') if values.first > values.last
    return if errors.any? { |item| item[:path] == 'timezone' }

    zone = ActiveSupport::TimeZone[@definition.fetch('timezone')]
    days = zone.at(values.last).to_date - zone.at(values.first).to_date
    error("#{prefix}custom_until", 'range_limit') if days >= Reports::PanelDateRange::MAX_RANGE_DAYS
  end

  def validate_widgets
    widgets = @definition['widgets']
    return error('widgets', 'invalid_shape') unless widgets.is_a?(Array)
    return error('widgets', 'widget_limit') unless widgets.size.between?(1, SavedReportPanel::MAX_WIDGETS)

    ids = []
    widgets.each_with_index do |widget, index|
      path = "widgets.#{index}"
      next error(path, 'invalid_shape') unless widget.is_a?(Hash)

      error("#{path}.id", 'duplicate_id') if ids.include?(widget['id'])
      ids << widget['id']
      validate_widget(widget, path)
    end
  end

  def validate_widget(widget, path)
    return error(path, 'unknown_key') if (widget.keys - WIDGET_KEYS).any?
    return error(path, 'invalid_shape') if STRING_FIELDS.any? { |key| widget.key?(key) && !widget[key].is_a?(String) }

    validate_widget_identity(widget, path)
    return validate_block(widget, path) if widget['type'] == 'block'

    validate_existing_widget(widget, path)
    validate_visualization(widget, path)
    validate_widget_filters(widget, path)
    validate_dates(widget, path)
    @attribute_validator.validate_widget(widget, path)
  end

  def validate_block(widget, path)
    Reports::PanelBlockValidator.new(widget: widget, account: @account, errors: errors, path: path).validate
    return unless widget['block'].is_a?(Hash)

    validate_widget_filters(widget, path)
  end

  def validate_widget_identity(widget, path)
    error("#{path}.id", 'invalid_value') if widget['id'].blank?
    error("#{path}.size", 'invalid_value') if widget.key?('size') && %w[sm md lg full].exclude?(widget['size'])
    error("#{path}.scope_type", 'legacy_scope') if widget.key?('scope_type') && widget['scope_type'] != 'account'
    error("#{path}.scope_id", 'legacy_scope') unless widget['scope_id'].nil?
  end

  def validate_existing_widget(widget, path)
    candidate = SavedReportPanel.new(widgets: [widget])
    Reports::PanelWidgetValidator.new(candidate).validate
    candidate.errors.full_messages.each { |message| error(path, 'invalid_widget', message) }
  end

  def validate_visualization(widget, path)
    return unless widget['type'] == 'chart'

    error("#{path}.chart_kind", 'unsupported_visualization') unless widget.fetch('chart_kind', 'bar') == 'bar'
    error("#{path}.group_by", 'invalid_granularity') unless Reports::PanelCapabilities::GRANULARITIES.include?(widget.fetch('group_by', 'day'))
    return if widget['source'] == 'aggregation'

    allowed = Reports::PanelCapabilities.new(account: @account).metric_capability(widget['metric'])[:visualizations]
    error("#{path}.type", 'unsupported_visualization') unless allowed.include?('chart')
  end

  def validate_widget_filters(widget, path)
    case widget['filter_scope']
    when 'panel'
      error("#{path}.filters", 'inactive_filters') if widget.key?('filters') || widget.key?('date_preset')
      filters = @definition['filters']
    when 'custom'
      filters = widget['filters']
      validate_range(widget, "#{path}.")
    else
      return error("#{path}.filter_scope", 'invalid_value')
    end
    @filter_validator.validate(filters, path: "#{path}.filters", entities: filter_entities(widget))
  end

  def filter_entities(widget)
    return %w[conversation contact] if widget['type'] == 'block'

    contacts = widget['metric'] == 'contacts_count' || (widget['source'] == 'aggregation' && widget['aggregation_entity'] == 'contacts')
    contacts ? ['contact'] : %w[conversation contact]
  end

  def validate_dates(widget, path)
    error("#{path}.date_basis", 'incompatible_date') unless date_bases(widget).include?(widget['date_basis'])
    if widget['date_basis'] == 'attribute'
      return error("#{path}.date_attribute", 'unavailable_field') if widget['date_attribute'].blank?
    else
      return error("#{path}.date_attribute", 'incompatible_date') if widget['date_attribute'].present?

      return
    end

    return error("#{path}.date_attribute", 'unavailable_field') unless widget['date_attribute'].start_with?('ca:')

    entity = widget['aggregation_entity'] == 'contacts' ? 'contact' : 'conversation'
    @attribute_validator.validate(widget['date_attribute'], entity, Reports::PanelCapabilities::DATE_TYPES, "#{path}.date_attribute")
  end

  def date_bases(widget)
    if widget['source'] == 'aggregation'
      return [widget['aggregation_entity'] == 'contacts' ? 'contact_created' : 'conversation_created', 'attribute']
    end
    return %w[conversation_created attribute] if widget['type'] == 'table'
    return %w[conversation_created attribute] if %w[conversations_count unique_contacts_count].include?(widget['metric'])

    Reports::PanelCapabilities.new(account: @account).metric_capability(widget['metric'])[:date_bases]
  end

  def error(path, code, detail = nil)
    errors << { path: path, code: code, detail: detail }.compact
  end
end
