module Reports::PanelMeasurements
  EVENT_NAMES = { 'avg_first_response_time' => 'first_response', 'avg_resolution_time' => 'conversation_resolved',
                  'reply_time' => 'reply_time' }.freeze

  private

  def preset_measure(since_time, until_time)
    conversations = filtered_conversations_scope(since_time, until_time)
    ids = conversations.unscope(:order).reselect(:id)
    metric = @widget.fetch(:metric)
    return [contact_population.where(created_at: since_time..until_time), :count] if metric == 'contacts_count'
    return [conversations, :count] if metric == 'conversations_count'
    return [conversations, :unique_contacts] if metric == 'unique_contacts_count'
    return [resolution_events_scope(since_time, until_time), :resolutions] if metric == 'resolutions_count'
    return [filtered_events_scope(ids, since_time, until_time, EVENT_NAMES.fetch(metric)), :average] if EVENT_NAMES.key?(metric)

    messages = filtered_messages_scope(ids, since_time, until_time)
    [metric == 'incoming_messages_count' ? messages.incoming : messages.outgoing, :count]
  end

  def calculate_measure(scope, operation)
    case operation
    when :average then scope.average(average_value_key)
    when :unique_contacts then scope.distinct.count(:contact_id)
    when :resolutions then scope.distinct.count(:conversation_id)
    else scope.count
    end
  end

  def build_metric_widget(widget, since_time, until_time)
    return build_aggregation_metric_widget(widget, since_time, until_time) if aggregation_source?(widget)

    scope, operation = preset_measure(since_time, until_time)
    value = calculate_measure(scope, operation)
    value = value.to_f if operation == :average && value
    samples = operation == :average ? scope.where.not(average_value_key => nil).count : nil
    widget.slice(:id, :type, :title, :metric, :source).merge(value: value, samples: samples, state: value.nil? ? 'empty' : 'ready')
  end

  def build_chart_widget(widget, since_time, until_time)
    return build_aggregation_chart_widget(widget, since_time, until_time) if aggregation_source?(widget)
    return attribute_chart(widget, since_time, until_time) if widget[:date_basis] == 'attribute'

    scope, operation = preset_measure(since_time, until_time)
    scope = scope.joins(:conversation) if scope.klass != Conversation && widget[:date_basis] != 'event'
    points = series_points(scope, operation, since_time, until_time)
    widget.slice(:id, :type, :title, :metric, :source).merge(chart_kind: 'bar', points: points, state: series_state(points, operation))
  end

  def series_points(scope, operation, since_time, until_time)
    axis = chart_axis(scope)
    grouped = scope.group_by_period(@widget.fetch(:group_by, 'day'), axis, range: since_time..until_time,
                                                                           default_value: operation == :average ? nil : 0,
                                                                           time_zone: @timezone, permit: Reports::PanelCapabilities::GRANULARITIES)
    values = calculate_measure(grouped, operation)
    samples = operation == :average ? grouped.where.not(average_value_key => nil).count : {}
    values.map do |date, value|
      value = value.to_f if operation == :average && value
      { timestamp: date.in_time_zone(@timezone).to_i, value: value, count: samples[date] }
    end
  end

  def chart_axis(scope)
    return "#{scope.table_name}.created_at" if @widget[:date_basis] == 'event' || scope.klass == Conversation

    'conversations.created_at'
  end

  def attribute_chart(widget, since_time, until_time)
    adapted = widget.merge(source: 'aggregation', aggregation_op: 'count', aggregation_entity: 'conversations', aggregation_field: '')
    build_aggregation_chart_widget(adapted, since_time, until_time).merge(metric: widget[:metric], source: 'preset')
  end

  def aggregate_numeric_values(values, operation)
    return nil if values.empty? && %w[avg min max].include?(operation)

    super
  end

  def build_aggregation_metric_widget(widget, since_time, until_time)
    values = aggregation_field_values(widget.fetch(:aggregation_entity, 'conversations'), widget.fetch(:aggregation_field, ''),
                                      since_time, until_time, op: widget.fetch(:aggregation_op, 'count'))
    value = aggregate_numeric_values(values, widget.fetch(:aggregation_op, 'count'))
    widget.slice(:id, :type, :title, :source, :aggregation_op, :aggregation_field, :aggregation_entity)
          .merge(value: value, samples: values.size, state: value.nil? ? 'empty' : 'ready')
  end

  def build_aggregation_chart_widget(widget, since_time, until_time)
    points = aggregation_series(widget, since_time, until_time)
    widget.slice(:id, :type, :title, :source, :aggregation_op, :aggregation_field, :aggregation_entity)
          .merge(chart_kind: 'bar', points: points, state: series_state(points, widget[:aggregation_op]),
                 samples: points.sum { |point| point[:count] })
  end

  def aggregation_series(widget, since_time, until_time)
    attribute = widget[:date_attribute].presence&.delete_prefix('ca:')
    group_by = widget.fetch(:group_by, 'day')
    records = aggregation_source_records(widget.fetch(:aggregation_entity, 'conversations'), since_time, until_time)
    buckets = records.group_by { |record| record_bucket_time(record, attribute, @timezone)&.then { |time| period_start(time, group_by) } }
    cursor = period_start(since_time.in_time_zone(@timezone), group_by)
    points = []
    while cursor <= until_time.in_time_zone(@timezone)
      values = aggregation_bucket_values(buckets[cursor] || [], widget)
      points << { timestamp: cursor.to_i, value: aggregate_numeric_values(values, widget.fetch(:aggregation_op, 'count')), count: values.size }
      cursor += period_step(group_by)
    end
    points
  end

  def aggregation_bucket_values(records, widget)
    field = widget[:aggregation_field]
    records.filter_map do |record|
      value = field.blank? ? 1 : record.custom_attributes[field.delete_prefix('ca:')]
      next if custom_attr_blank?(value)

      widget.fetch(:aggregation_op, 'count') == 'count' ? 1 : CustomAttributes::NumericParser.parse(value)
    end
  end
end
