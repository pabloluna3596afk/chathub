class Reports::PanelExecutionService
  STATEMENT_TIMEOUT_MS = 15_000
  RANGE_KEYS = %w[date_preset custom_since custom_until].freeze
  DEFINITION_ERRORS = %w[invalid_shape unknown_key unsupported_version duplicate_id widget_limit invalid_timezone invalid_name].freeze

  def initialize(definition:, panel:, account:, user:, overrides: {})
    @definition = definition.deep_stringify_keys
    @panel = panel
    @account = account
    @user = user
    @overrides = overrides.deep_stringify_keys
    @now = Time.current
  end

  def perform(widget_id: nil)
    authorize_panel!
    validate_structure!
    @filter_overrides = Reports::PanelFilterOverrides.new(@overrides.fetch('filters', [])).validate!
    validate_overrides!
    range = Reports::PanelCalendarRange.resolve(@definition, timezone: @definition.fetch('timezone'), now: @now)
    @definition.symbolize_keys.slice(:name, :description, :date_preset, :business_hours, :schema_version, :timezone).merge(
      panel_id: @panel.id, since: range.first.to_i, until: range.last.to_i - 1, calculated_at: @now.iso8601,
      widgets: selected_widgets(widget_id).map do |widget, index|
        authorize_panel!
        execute(widget, index)
      end
    )
  end

  private

  def authorize_panel!
    access = Reports::PanelAccess.new(account: @account, user: @user)
    return SavedReportPanel.uncached { access.authorize!(SavedReportPanel.find(@panel.id)) } if @panel.persisted?

    raise Pundit::NotAuthorizedError unless @panel.account_id == @account.id && access.administrator?
  end

  def selected_widgets(widget_id)
    widgets = @definition.fetch('widgets').each_with_index.to_a
    return widgets if widget_id.nil?

    selected = widgets.select { |widget, _index| widget['id'] == widget_id }
    raise CustomExceptions::InvalidPanelDefinition, [{ path: 'widget_id', code: 'unavailable_field' }] if selected.empty?

    selected
  end

  def validate_structure!
    errors = validator(@definition).validate(preview: true).select do |error|
      DEFINITION_ERRORS.include?(error[:code]) || !error[:path].start_with?('widgets.', 'filters')
    end
    raise CustomExceptions::InvalidPanelDefinition, errors if errors.any?
  end

  def validator(definition)
    Reports::PanelDefinitionValidator.new(definition: definition, account: @account, user: @user, validate_recipients: false)
  end

  def validate_overrides!
    errors = []
    errors << { path: 'overrides', code: 'unknown_key' } if (@overrides.keys - %w[filters range]).any?
    errors.concat(validate_override_range) if @overrides.key?('range')
    field_validator = Reports::PanelFilterValidator.new(account: @account, user: @user, errors: errors)
    @overrides.fetch('filters', []).each_with_index do |filter, index|
      field_validator.validate_identity(filter, path: "overrides.filters.#{index}") if filter['operation'] == 'remove'
    end
    raise CustomExceptions::InvalidPanelDefinition, errors if errors.any?
  end

  def validate_override_range
    range = @overrides['range']
    unless range.is_a?(Hash) && (range.keys - RANGE_KEYS).empty?
      raise CustomExceptions::InvalidPanelDefinition, [{ path: 'overrides.range', code: 'invalid_shape' }]
    end

    candidate = @definition.except(*RANGE_KEYS).merge(range)
    validator(candidate).validate(preview: true).select { |error| RANGE_KEYS.include?(error[:path]) }
  end

  def effective_definition(widget)
    own = widget['filter_scope'] == 'custom'
    filters = @filter_overrides.apply(own ? widget.fetch('filters') : @definition.fetch('filters'))
    range = @overrides['range'] || (own ? widget.slice(*RANGE_KEYS) : @definition.slice(*RANGE_KEYS))
    active = widget.except('filters', *RANGE_KEYS).merge('filter_scope' => 'panel')
    @definition.except(*RANGE_KEYS).merge(range).merge('filters' => filters, 'widgets' => [active])
  end

  def execute(widget, index)
    effective = effective_definition(widget)
    errors = validator(effective).validate(preview: true)
    return error_result(widget, error_code(effective), errors: errors, index: index) if errors.any?

    since_time, exclusive_until = Reports::PanelCalendarRange.resolve(effective, timezone: @definition.fetch('timezone'), now: @now)
    result = calculate(effective, widget, since_time, exclusive_until)
    result.merge(state: result[:state] || 'ready', context: context(widget, effective, since_time, exclusive_until))
  rescue Reports::PanelBlockRunner::RecordLimitExceeded
    error_result(widget, 'too_many_records')
  rescue ActiveRecord::QueryCanceled
    error_result(widget, 'query_timeout')
  rescue StandardError => e
    Rails.logger.error("Panel widget #{widget['id']}: #{e.class.name}")
    error_result(widget, 'calculation_failed')
  end

  # A reader outside a filtered inbox gets "no access", never a partial figure.
  def error_code(effective)
    return 'invalid_configuration' if Reports::PanelAccess.new(account: @account, user: @user).administrator?

    ids = effective.fetch('filters').select { |filter| filter['attribute_key'] == 'inbox_id' }.flat_map { |filter| Array(filter['values']) }
    hidden = @account.inboxes.where(id: ids).where.not(id: @user.inboxes.select(:id)).exists?
    hidden ? 'permission_denied' : 'invalid_configuration'
  end

  def calculate(effective, widget, since_time, exclusive_until)
    panel = @panel.dup
    panel.filters = effective.fetch('filters')
    panel.date_preset = effective.fetch('date_preset')
    ActiveRecord::Base.transaction(requires_new: true) do
      ActiveRecord::Base.connection.execute("SET LOCAL statement_timeout = #{STATEMENT_TIMEOUT_MS}")
      runner = Reports::PanelBlockRunner.new(panel: panel, widget: widget, account: @account, user: @user, timezone: @definition.fetch('timezone'))
      runner.calculate(since_time, exclusive_until)
    end
  end

  def context(widget, effective, since_time, exclusive_until)
    {
      filter_scope: widget.fetch('filter_scope'), saved_filters: widget['filter_scope'] == 'custom' ? widget['filters'] : @definition['filters'],
      filters: effective.fetch('filters'), overrides: @overrides, date_basis: widget.fetch('date_basis'), date_attribute: widget['date_attribute'],
      display_values: display_filter_values(effective.fetch('filters')),
      saved_display_values: display_filter_values(widget['filter_scope'] == 'custom' ? widget['filters'] : @definition['filters']),
      date_preset: effective.fetch('date_preset'), since: since_time.to_i, until: exclusive_until.to_i - 1,
      timezone: @definition.fetch('timezone'), business_hours: @definition.fetch('business_hours', false), calculated_at: @now.iso8601
    }
  end

  def display_filter_values(filters)
    filters.to_h do |filter|
      field = filter.fetch('attribute_key')
      relation = Reports::PanelFilterValidator::RESOURCE_FIELDS[field]
      values = filter.fetch('values')
      if relation && filter.fetch('custom_attribute_type') == ''
        column = field == 'campaign_id' ? :display_id : :id
        values = @account.public_send(relation).where(column => values).map { |record| record.try(:available_name).presence || record.name }
      end
      [Reports::PanelFilterValidator.identity(filter).join(':'), values]
    end
  end

  def error_result(widget, code, errors: [], index: nil)
    { id: widget['id'], type: widget['type'], title: widget['title'], state: 'error', error: code, value: nil, rows: [], points: [],
      validation_errors: errors.map { |error| error.merge(path: error[:path].sub('widgets.0', "widgets.#{index}")) } }
  end
end
