class Reports::PanelDefinitionValidator
  KEYS = %w[schema_version timezone name description favorite business_hours date_preset custom_since custom_until
            date_attribute filters widgets calculations sharing].freeze
  BOOLEAN_VALUES = [true, false].freeze
  CALENDAR_TIMESTAMP_RANGE = (Time.utc(1, 1, 1).to_i...Time.utc(10_000, 1, 1).to_i)
  WIDGET_KEYS = %w[id type title size filter_scope filters date_preset custom_since custom_until date_basis date_attribute block
                   layout].freeze
  STRING_FIELDS = %w[id type title size date_basis date_attribute filter_scope].freeze

  attr_reader :errors

  def initialize(definition:, account:, user:, validate_recipients: true, saved_sharing: {})
    @definition = definition.is_a?(Hash) ? definition.deep_stringify_keys : definition
    @account = account
    @user = user
    @validate_recipients = validate_recipients
    @saved_sharing = saved_sharing
    @errors = []
    @filter_validator = Reports::PanelFilterValidator.new(account: account, user: user, errors: errors)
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
    Reports::PanelLayoutValidator.new(definition: @definition, account: @account, errors: errors,
                                      validate_recipients: @validate_recipients, saved_sharing: @saved_sharing).validate
    @filter_validator.validate(@definition['filters'], path: 'filters')
    @calculations = Reports::PanelCalculations.new(account: @account, calculations: @definition.fetch('calculations', []))
    errors.concat(@calculations.validate)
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

    ids = {}
    widgets.each_with_index do |widget, index|
      path = "widgets.#{index}"
      next error(path, 'invalid_shape') unless widget.is_a?(Hash)

      error("#{path}.id", 'duplicate_id') if ids.key?(widget['id'])
      ids[widget['id']] = true
      validate_widget(widget, path)
    end
  end

  def validate_widget(widget, path)
    return error(path, 'unknown_key') if (widget.keys - WIDGET_KEYS).any?
    return error(path, 'invalid_shape') if STRING_FIELDS.any? { |key| widget.key?(key) && !widget[key].is_a?(String) }
    return error("#{path}.type", 'unsupported_value') unless widget['type'] == 'block'

    validate_identity(widget, path)
    Reports::PanelBlockValidator.new(widget: widget, account: @account, errors: errors, path: path, calculations: @calculations).validate
    validate_widget_filters(widget, path)
  end

  def validate_identity(widget, path)
    error("#{path}.id", 'invalid_value') if widget['id'].blank?
    error("#{path}.size", 'invalid_value') if widget.key?('size') && %w[sm md lg full].exclude?(widget['size'])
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
    @filter_validator.validate(filters, path: "#{path}.filters")
  end

  def error(path, code)
    errors << { path: path, code: code }
  end
end
