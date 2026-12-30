module Reports::PanelPopulation
  NEGATIVE_OPERATORS = %w[not_equal_to does_not_contain].freeze

  private

  def conversations_matching_filters_without_date
    @conversations_matching_filters_without_date ||= begin
      scope = Conversations::PermissionFilterService.new(@account.conversations, @user, @account).perform
      scope = apply_conditions(scope, conversation_filter_payload, :conversation)
      contact_filters? ? scope.where(contact_id: filtered_contact_ids) : scope
    end
  end

  def contact_population
    @contact_population ||= begin
      contacts = Contacts::PermissionFilterService.new(@account.contacts, @user, @account).perform
      apply_conditions(contacts, contact_filter_payload, :contact)
    end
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

  def parse_custom_attribute_time(value)
    return nil if value.blank?

    ActiveSupport::TimeZone[@timezone].parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def conversation_filters?
    conversation_filter_payload.present?
  end

  def contact_filters?
    contact_filter_payload.present?
  end

  def conversation_filter_payload
    @conversation_filter_payload ||= @panel.filters.map(&:with_indifferent_access).reject do |filter|
      SavedReportPanel::CONTACT_FILTER_TYPES.include?(filter['custom_attribute_type'])
    end
  end

  def contact_filter_payload
    @contact_filter_payload ||= @panel.filters.map(&:with_indifferent_access).select do |filter|
      SavedReportPanel::CONTACT_FILTER_TYPES.include?(filter['custom_attribute_type'])
    end
  end
end
