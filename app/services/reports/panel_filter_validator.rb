class Reports::PanelFilterValidator
  KEYS = %w[attribute_key custom_attribute_type filter_operator values query_operator].freeze
  ENTITIES = { '' => 'conversation', 'conversation_attribute' => 'conversation',
               'contact' => 'contact', 'contact_attribute' => 'contact' }.freeze
  PRESENCE_OPERATORS = %w[is_present is_not_present].freeze
  SELECTION_OPERATORS = %w[equal_to not_equal_to contains does_not_contain].freeze
  TEXT_OPERATORS = (SELECTION_OPERATORS + PRESENCE_OPERATORS).freeze
  ORDERED_OPERATORS = %w[equal_to not_equal_to is_greater_than is_less_than is_present is_not_present].freeze
  RESOURCE_FIELDS = { 'inbox_id' => :inboxes, 'assignee_id' => :users, 'assigned_agent_id' => :users,
                      'team_id' => :teams, 'contact_id' => :contacts, 'campaign_id' => :campaigns }.freeze

  def self.identity(filter)
    [ENTITIES.fetch(filter['custom_attribute_type'], 'conversation'), filter['attribute_key']]
  end

  def initialize(account:, user:, errors:)
    @account = account
    @user = user
    @errors = errors
    @config = YAML.safe_load_file(Rails.root.join('lib/filters/filter_keys.yml'))
  end

  def validate(filters, path:, entities: %w[conversation contact])
    return error(path, 'invalid_shape') unless filters.is_a?(Array)
    return error(path, 'filter_limit') if filters.size > SavedReportPanel::MAX_FILTERS

    identities = []
    filters.each_with_index do |filter, index|
      item_path = "#{path}.#{index}"
      next error(item_path, 'invalid_shape') unless filter.is_a?(Hash)

      filter = filter.stringify_keys
      identity = self.class.identity(filter)
      error(item_path, 'duplicate_field') if identities.include?(identity)
      identities << identity
      validate_condition(filter, item_path, entities)
    end
  end

  def validate_identity(filter, path:)
    entity = ENTITIES.fetch(filter['custom_attribute_type'])
    error(path, 'unavailable_field') unless field_descriptor(filter, entity)
  end

  private

  def validate_condition(filter, path, entities)
    error(path, 'unknown_key') if (filter.keys - KEYS).any?
    error("#{path}.query_operator", 'invalid_operator') unless [nil, 'AND'].include?(filter['query_operator'])
    entity = ENTITIES[filter['custom_attribute_type']]
    return error(path, 'invalid_entity') unless entity
    return error(path, 'incompatible_filter') unless entities.include?(entity)

    descriptor = field_descriptor(filter, entity)
    return error("#{path}.attribute_key", 'unavailable_field') unless descriptor
    return error("#{path}.filter_operator", 'invalid_operator') unless descriptor.fetch('filter_operators').include?(filter['filter_operator'])

    validate_values(filter, descriptor, path)
  end

  def field_descriptor(filter, entity)
    key = filter['attribute_key']
    return unless key.is_a?(String)

    unless custom?(filter)
      field = @config.fetch("#{entity}s")[key]
      return field unless field&.fetch('automation_only', false)

      return nil
    end

    custom_descriptor(key, entity)
  end

  def custom_descriptor(key, entity)
    definition = @account.custom_attribute_definitions.find_by(attribute_key: key, attribute_model: "#{entity}_attribute")
    return unless definition

    type = definition.attribute_display_type
    operators = Reports::PanelCapabilities::NUMERIC_TYPES.include?(type) ? ORDERED_OPERATORS : TEXT_OPERATORS
    operators = ORDERED_OPERATORS if Reports::PanelCapabilities::DATE_TYPES.include?(type)
    { 'data_type' => type, 'filter_operators' => operators, 'attribute_values' => definition.attribute_values }
  end

  def custom?(filter)
    %w[conversation_attribute contact_attribute].include?(filter['custom_attribute_type'])
  end

  def validate_values(filter, descriptor, path)
    values = filter['values']
    return error("#{path}.values", 'invalid_shape') unless values.is_a?(Array)
    return error("#{path}.values", 'invalid_value') unless valid_cardinality?(filter['filter_operator'], values)

    return error("#{path}.values", 'invalid_value') unless values.all? { |value| valid_value?(filter, descriptor, value) }

    validate_references(filter, path) unless custom?(filter)
  end

  def validate_references(filter, path)
    validate_resources(filter, path) if RESOURCE_FIELDS.key?(filter['attribute_key'])
    validate_labels(filter, path) if filter['attribute_key'] == 'labels'
  end

  def valid_cardinality?(operator, values)
    return values.empty? if PRESENCE_OPERATORS.include?(operator)
    return values.size.between?(1, 100) && values.uniq == values if SELECTION_OPERATORS.include?(operator)

    values.size == 1
  end

  def valid_value?(filter, descriptor, value)
    return value.is_a?(Integer) && value.between?(1, 998) if filter['filter_operator'] == 'days_before'
    return standard_value?(filter, descriptor, value) unless custom?(filter)

    typed_value?(descriptor, value)
  end

  def standard_value?(filter, descriptor, value)
    return value.is_a?(Integer) && value.positive? if RESOURCE_FIELDS.key?(filter['attribute_key'])
    return Conversation.statuses.key?(value) if filter['attribute_key'] == 'status'
    return Conversation.priorities.key?(value) if filter['attribute_key'] == 'priority'

    typed_value?(descriptor, value)
  end

  def typed_value?(descriptor, value)
    case descriptor['data_type'].downcase
    when 'number', 'numeric', 'currency', 'percent' then value.is_a?(Numeric) && value.finite?
    when 'checkbox', 'boolean' then [true, false].include?(value)
    when 'date', 'datetime', 'timestamp' then temporal_value?(descriptor['data_type'], value)
    else text_value?(descriptor, value)
    end
  rescue ArgumentError
    false
  end

  def temporal_value?(type, value)
    return false unless value.is_a?(String)
    return Date.iso8601(value).iso8601 == value if type == 'date'

    value.match?(/(?:Z|[+-]\d{2}:\d{2})\z/) && Time.iso8601(value)
  end

  def text_value?(descriptor, value)
    return false unless value.is_a?(String)
    return descriptor.fetch('attribute_values').include?(value) if %w[list multi_list].include?(descriptor['data_type'])

    true
  end

  def validate_resources(filter, path)
    relation = @account.public_send(RESOURCE_FIELDS.fetch(filter['attribute_key']))
    # Without a user only the account is checked: a saved panel outlives the membership of its author.
    if @user && filter['attribute_key'] == 'inbox_id' && !@account.account_users.find_by!(user: @user).administrator?
      relation = relation.where(id: @user.inboxes.select(:id))
    end
    values = filter.fetch('values')
    column = filter['attribute_key'] == 'campaign_id' ? :display_id : :id
    error("#{path}.values", 'unavailable_selection') unless relation.where(column => values).count == values.size
  end

  def validate_labels(filter, path)
    values = filter.fetch('values')
    error("#{path}.values", 'unavailable_selection') unless @account.labels.where(title: values).count == values.size
  end

  def error(path, code)
    @errors << { path: path, code: code }
  end
end
