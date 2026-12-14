module Reports::PanelPopulation
  NEGATIVE_OPERATORS = %w[not_equal_to does_not_contain].freeze

  private

  def timezone_name
    @timezone
  end

  def conversations_matching_filters_without_date
    @conversations_matching_filters_without_date ||= begin
      scope = Conversations::PermissionFilterService.new(@account.conversations, @user, @account).perform
      scope = apply_conditions(scope, conversation_filter_payload, :conversation)
      contact_filters? ? scope.where(contact_id: filtered_contact_ids) : scope
    end
  end

  def contact_population
    @contact_population ||= apply_conditions(@account.contacts, contact_filter_payload, :contact)
  end

  def filtered_contact_ids
    contact_population.reselect(:id)
  end

  def apply_conditions(scope, conditions, entity)
    conditions.reduce(scope) do |records, condition|
      values = condition[:values]
      selections = values.size > 1 ? values.zip : [values]
      alternatives = selections.map do |selection|
        matches = condition_records(condition.merge(values: selection, query_operator: nil), entity)
        records.where(id: matches.unscope(:limit, :offset, :order).reselect(:id))
      end
      negative = NEGATIVE_OPERATORS.include?(condition[:filter_operator])
      alternatives.reduce { |combined, match| negative ? combined.and(match) : combined.or(match) }
    end
  end

  def condition_records(condition, entity)
    return Contacts::FilterService.new(@account, @user, { payload: [condition] }).perform[:contacts] if entity == :contact

    Conversations::FilterService.new({ payload: [condition] }, @user, @account).perform[:conversations]
  end

  def filtered_conversations_scope(since_time, until_time)
    scope = conversations_matching_filters_without_date
    return scope if @widget[:date_basis] == 'event'
    return attribute_population(scope, since_time, until_time) if @widget[:date_basis] == 'attribute'

    scope.where(created_at: since_time..until_time)
  end

  def attribute_population(scope, since_time, until_time)
    key = @widget.fetch(:date_attribute).delete_prefix('ca:')
    ids = []
    @excluded_dates = 0
    scope.unscope(:order).find_each do |record|
      value = record.custom_attributes[key]
      timestamp = value.present? ? ActiveSupport::TimeZone[@timezone].parse(value.to_s) : nil
      @excluded_dates += 1 if timestamp.nil?
      ids << record.id if timestamp && timestamp >= since_time && timestamp <= until_time
    rescue ArgumentError
      @excluded_dates += 1
    end
    scope.where(id: ids)
  end

  def aggregation_source_records(entity, since_time, until_time, **)
    return each_conversation_in_batches(filtered_conversations_scope(since_time, until_time)) unless entity == 'contacts'

    scope = contact_population
    scope = if @widget[:date_basis] == 'attribute'
              attribute_population(scope, since_time, until_time)
            else
              scope.where(created_at: since_time..until_time)
            end
    scope.to_a
  end

  def filtered_messages_scope(conv_ids, since_time, until_time)
    scope = @account.messages.where(conversation_id: conv_ids).unscope(:order)
    @widget[:date_basis] == 'event' ? scope.where(created_at: since_time..until_time) : scope
  end

  def filtered_events_scope(conv_ids, since_time, until_time, event_name)
    scope = ReportingEvent.where(account_id: @account.id, conversation_id: conv_ids, name: event_name)
    @widget[:date_basis] == 'event' ? scope.where(created_at: since_time..until_time) : scope
  end

  def resolution_events_scope(since_time, until_time)
    filtered_events_scope(filtered_conversation_ids_subquery(since_time, until_time), since_time, until_time, 'conversation_resolved')
  end

  def parse_custom_attribute_time(value)
    return nil if value.blank?

    ActiveSupport::TimeZone[@timezone].parse(value.to_s)
  rescue ArgumentError
    nil
  end
end
