class Reports::PanelCapabilities
  GRANULARITIES = %w[day week month].freeze
  NUMERIC_TYPES = %w[number currency percent].freeze
  DATE_TYPES = %w[date datetime].freeze
  EVENT_METRICS = {
    'incoming_messages_count' => 'message',
    'outgoing_messages_count' => 'message',
    'avg_first_response_time' => 'first_response',
    'avg_resolution_time' => 'conversation_resolved',
    'reply_time' => 'reply_time',
    'resolutions_count' => 'conversation_resolved'
  }.freeze

  def initialize(account:)
    @account = account
  end

  def perform
    {
      schema_version: 2,
      blocks: Reports::PanelBlockCatalog.new(account: @account).perform,
      execution_enabled: true,
      metrics: SavedReportPanel::ALLOWED_METRICS.index_with { |metric| metric_capability(metric) },
      aggregation: { entities: SavedReportPanel::AGGREGATION_ENTITIES, operations: SavedReportPanel::AGGREGATION_OPS,
                     visualizations: %w[metric chart], population: 'distinct_base_records' },
      tables: { kinds: SavedReportPanel::TABLE_KINDS, columns: Reports::PanelTableValidator::COLUMNS,
                pivot_measures: Reports::PanelPivotMeasure::SYSTEM_KEYS },
      granularities: GRANULARITIES,
      chart_kinds: ['bar'],
      date_presets: SavedReportPanel::DATE_PRESETS,
      attributes: attributes,
      filter_fields: filter_fields,
      attribution: { conversation: 'current', contact: 'current', reporting_event: 'captured' },
      limits: { widgets: SavedReportPanel::MAX_WIDGETS, filters: SavedReportPanel::MAX_FILTERS,
                panels: SavedReportPanel::MAX_PER_ACCOUNT, range_days: Reports::PanelDateRange::MAX_RANGE_DAYS }
    }
  end

  def metric_capability(metric)
    event = EVENT_METRICS[metric]
    contact = metric == 'contacts_count'
    creation_basis = contact ? 'contact_created' : 'conversation_created'
    date_bases = event ? %w[event conversation_created] : [creation_basis]
    {
      population: contact ? 'contacts' : 'conversations',
      distinct: { 'unique_contacts_count' => 'contact_id' }[metric],
      event: event,
      date_bases: date_bases,
      custom_date_axis: %w[conversations_count unique_contacts_count].include?(metric),
      default_date_basis: date_bases.first,
      visualizations: %w[unique_contacts_count contacts_count].include?(metric) ? ['metric'] : %w[metric chart],
      unit: %w[avg_first_response_time avg_resolution_time reply_time].include?(metric) ? 'seconds' : 'count',
      filter_entities: contact ? ['contact'] : %w[conversation contact]
    }
  end

  private

  def attributes
    @account.custom_attribute_definitions.where(attribute_model: %w[conversation_attribute contact_attribute]).order(:id).map do |definition|
      type = definition.attribute_display_type
      {
        key: definition.attribute_key, entity: definition.attribute_model.delete_suffix('_attribute'), type: type,
        operations: NUMERIC_TYPES.include?(type) ? SavedReportPanel::AGGREGATION_OPS : ['count'],
        date_axis: DATE_TYPES.include?(type)
      }
    end
  end

  def filter_fields
    config = YAML.safe_load_file(Rails.root.join('lib/filters/filter_keys.yml'))
    %w[conversations contacts].to_h do |entity|
      fields = config.fetch(entity).reject { |_key, field| field['automation_only'] }
      [entity, fields.transform_values { |field| field.slice('data_type', 'filter_operators') }]
    end
  end
end
