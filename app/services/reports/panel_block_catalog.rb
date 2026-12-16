class Reports::PanelBlockCatalog
  KINDS = %w[number line bars donut table meter text].freeze
  GROUPS = %w[none inbox agent day week month channel tag].freeze
  COLORS = %w[blue green amber violet].freeze
  ATTRIBUTE_MODELS = %w[conversation_attribute contact_attribute].freeze
  GROUPABLE_TYPES = %w[text link list checkbox].freeze
  OPERATIONS = {
    'text' => %w[count distinct], 'link' => %w[count distinct], 'number' => %w[count distinct sum avg min max],
    'currency' => %w[count distinct sum avg min max], 'percent' => %w[avg min max],
    'date' => %w[count min max], 'datetime' => %w[count min max], 'list' => %w[count],
    'checkbox' => %w[count checked_percent]
  }.freeze
  CALCULATIONS = {
    'conversations' => %w[conversations_count resolved_count resolved_percent],
    'contacts' => %w[contacts_count writing_contacts],
    'messages' => %w[incoming_messages_count outgoing_messages_count],
    'appointments' => %w[appointments_count confirmed_count confirmed_percent]
  }.freeze

  def initialize(account:)
    @account = account
  end

  def perform
    { kinds: KINDS, sources: CALCULATIONS, groups: GROUPS, attributes: attributes,
      operators: Reports::PanelCalculations::OPERATORS, metrics: Reports::PanelCalculations::METRICS }
  end

  def attributes
    @account.custom_attribute_definitions.order(:id).filter_map do |field|
      operations = OPERATIONS[field.attribute_display_type]
      next unless operations && ATTRIBUTE_MODELS.include?(field.attribute_model)

      # A variable currency needs unit-aware grouping, reserved for the next contract.
      operations -= %w[sum avg min max] if field.currency? && field.analytics_unit.blank?
      { id: field.id.to_s, key: field.attribute_key, label: field.attribute_display_name,
        entity: field.attribute_model.delete_suffix('_attribute'), type: field.attribute_display_type,
        unit: field.analytics_unit, operations: operations,
        groupable: GROUPABLE_TYPES.include?(field.attribute_display_type),
        date_axis: Reports::PanelCapabilities::DATE_TYPES.include?(field.attribute_display_type) }
    end
  end
end
