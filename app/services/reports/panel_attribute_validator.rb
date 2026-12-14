class Reports::PanelAttributeValidator
  def initialize(account:, errors:)
    @account = account
    @errors = errors
  end

  def validate_widget(widget, path)
    entity = widget.fetch('aggregation_entity', 'conversations').delete_suffix('s')
    if widget['aggregation_field'].present?
      types = widget['aggregation_op'] == 'count' ? CustomAttributeDefinition.attribute_display_types.keys : Reports::PanelCapabilities::NUMERIC_TYPES
      validate(widget['aggregation_field'], entity, types, "#{path}.aggregation_field")
    end
    if widget['aggregation_group_field'].present?
      validate(widget['aggregation_group_field'], entity, Reports::PanelCapabilities::DATE_TYPES, "#{path}.aggregation_group_field")
      unless widget['date_basis'] == 'attribute' && widget['aggregation_group_field'] == widget['date_attribute']
        @errors << { path: "#{path}.aggregation_group_field", code: 'incompatible_date' }
      end
    end
    validate_table(widget, path) if widget['type'] == 'table'
  end

  def validate(field, entity, types, path)
    key = field.delete_prefix('ca:').delete_prefix('contact_ca:')
    definition = @account.custom_attribute_definitions.find_by(attribute_key: key, attribute_model: "#{entity}_attribute")
    return if field.match?(/\A(?:ca|contact_ca):/) && definition && types.include?(definition.attribute_display_type)

    @errors << { path: path, code: 'unavailable_field' }
  end

  private

  def validate_table(widget, path)
    return unless widget['columns'].is_a?(Array) && widget['columns'].all?(String)

    widget['columns'].each do |column|
      next unless column.start_with?('ca:', 'contact_ca:')

      validate_column(column, widget, path)
    end
    validate_dimensions(widget, path)
  end

  def validate_dimensions(widget, path)
    return unless widget['pivot'].is_a?(Hash)

    %w[row_attribute column_attribute].each do |key|
      field = widget['pivot'][key]
      next unless field.is_a?(String) && field.start_with?('ca:', 'contact_ca:')

      entity = field.start_with?('contact_ca:') ? 'contact' : 'conversation'
      validate(field, entity, CustomAttributeDefinition.attribute_display_types.keys, "#{path}.pivot.#{key}")
    end
  end

  def validate_column(column, widget, path)
    entity = column.start_with?('contact_ca:') || widget['table_kind'] == 'contacts' ? 'contact' : 'conversation'
    field, op = column.split('__', 2)
    types = op.nil? || op == 'count' ? CustomAttributeDefinition.attribute_display_types.keys : Reports::PanelCapabilities::NUMERIC_TYPES
    validate(field, entity, types, "#{path}.columns.#{column}")
  end
end
