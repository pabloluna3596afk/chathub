class Reports::PanelAttributeValidator
  def initialize(account:, errors:)
    @account = account
    @errors = errors
  end

  def validate(field, entity, types, path)
    key = field.delete_prefix('ca:')
    definition = @account.custom_attribute_definitions.find_by(attribute_key: key, attribute_model: "#{entity}_attribute")
    return if field.start_with?('ca:') && definition && types.include?(definition.attribute_display_type)

    @errors << { path: path, code: 'unavailable_field' }
  end
end
