class Reports::PanelConversionService
  SCOPE_FIELDS = { 'agent' => 'assignee_id', 'inbox' => 'inbox_id', 'team' => 'team_id', 'label' => 'labels' }.freeze

  def initialize(panel:, user:)
    @panel = panel
    @user = user
    @account = panel.account
  end

  def perform
    legacy_errors = validate_legacy_shape
    return { definition: nil, errors: legacy_errors, before: nil, after: nil, lock_version: @panel.lock_version } if legacy_errors.any?

    definition = proposed_definition
    errors = Reports::PanelDefinitionValidator.new(definition: definition, account: @account, user: @user).validate
    before = Reports::PanelRunnerService.new(panel: @panel, account: @account, user: @user).perform
    before[:widgets].each { |widget| widget[:error] = 'legacy_calculation_failed' if widget[:error] }
    after = errors.empty? ? Reports::PanelExecutionService.new(definition: definition, panel: @panel, account: @account, user: @user).perform : nil
    { definition: definition, errors: errors, before: before, after: after, lock_version: @panel.lock_version }
  end

  private

  def validate_legacy_shape
    errors = []
    errors << { path: 'filters', code: 'invalid_shape' } unless @panel.filters.is_a?(Array)
    return errors + [{ path: 'widgets', code: 'invalid_shape' }] unless @panel.widgets.is_a?(Array)

    @panel.widgets.each_with_index do |widget, index|
      code = legacy_widget_error(widget)
      errors << { path: "widgets.#{index}", code: code } if code
    end
    errors
  end

  def legacy_widget_error(widget)
    return 'invalid_shape' unless widget.is_a?(Hash)
    return 'unsupported_value' unless widget.fetch('scope_type', 'account') == 'account' || SCOPE_FIELDS.key?(widget['scope_type'])
    return unless widget['filter_scope'] == 'custom'
    return 'invalid_shape' unless widget['filters'].is_a?(Array) && widget.key?('date_preset')
  end

  def proposed_definition
    original = @panel.panel_definition.deep_dup
    original.merge('schema_version' => 2, 'timezone' => Reports::PanelDateRange.timezone(@account).tzinfo.name,
                   'date_attribute' => '', 'widgets' => @panel.widgets.each_with_index.map { |widget, index| convert_widget(widget, index) },
                   'filters' => normalize_filters(@panel.filters))
  end

  def convert_widget(raw, index)
    widget = raw.deep_stringify_keys
    scope = widget.fetch('scope_type', 'account')
    own = widget.fetch('filter_scope', 'panel') == 'custom'
    conditions = normalize_filters(own ? widget['filters'] : @panel.filters)
    if SCOPE_FIELDS.key?(scope)
      conditions << scope_condition(scope, widget['scope_id'])
      own = true
    end
    apply_own_scope(widget, conditions) if own
    widget.except!('scope_type', 'scope_id')
    widget['id'] ||= "legacy_#{@panel.id}_#{index}"
    widget['filter_scope'] = own ? 'custom' : 'panel'
    widget['date_basis'] = default_date(widget)
    apply_attribute_date(widget)
    widget
  end

  def apply_own_scope(widget, conditions)
    widget['filters'] = conditions
    return if widget.key?('date_preset')

    widget.merge!(@panel.panel_definition.slice('date_preset', 'custom_since', 'custom_until'))
  end

  def apply_attribute_date(widget)
    return unless @panel.date_attribute.present? || widget['aggregation_group_field'].present?

    widget['date_basis'] = 'attribute'
    widget['date_attribute'] = widget['aggregation_group_field'].presence || @panel.date_attribute
  end

  def default_date(widget)
    return widget['aggregation_entity'] == 'contacts' ? 'contact_created' : 'conversation_created' if widget['source'] == 'aggregation'
    return 'conversation_created' if widget['type'] == 'table'

    Reports::PanelCapabilities.new(account: @account).metric_capability(widget['metric'])[:default_date_basis]
  end

  def scope_condition(scope, id)
    value = if scope == 'label'
              @account.labels.find_by(id: id)&.title || id
            else
              id.is_a?(String) && id.match?(/\A\d+\z/) ? id.to_i : id
            end
    { 'attribute_key' => SCOPE_FIELDS.fetch(scope), 'custom_attribute_type' => '', 'filter_operator' => 'equal_to',
      'values' => [value], 'query_operator' => nil }
  end

  def normalize_filters(filters)
    return filters unless filters.is_a?(Array)

    config = YAML.safe_load_file(Rails.root.join('lib/filters/filter_keys.yml')).fetch('conversations')
    filters.map do |raw|
      next raw unless raw.is_a?(Hash)

      filter = raw.deep_stringify_keys
      filter['custom_attribute_type'] ||= ''
      normalize_entity(filter, config)
      filter['query_operator'] = filter['query_operator']&.upcase
      normalize_values(filter)
    end
  end

  def normalize_entity(filter, config)
    return if filter['custom_attribute_type'] != '' || config.key?(filter['attribute_key'])

    filter['custom_attribute_type'] = 'conversation_attribute'
  end

  def normalize_values(filter)
    values = filter['values']
    return filter unless values.is_a?(Array)

    if Reports::PanelFilterValidator::RESOURCE_FIELDS.key?(filter['attribute_key'])
      filter['values'] = values.map { |value| value.is_a?(String) && value.match?(/\A\d+\z/) ? value.to_i : value }
    end
    filter
  end
end
