module Reports::PanelBlockMeasurements
  private

  def measure(records)
    return attribute_measure(records) if @field

    calculation = @block[:calculation]
    return records.map { |record| record.conversation.contact_id }.uniq.size if calculation == 'writing_contacts'
    return percentage(records, calculation) if %w[resolved_percent confirmed_percent].include?(calculation)

    count_records(records, calculation)
  end

  # Same result as `measure`, counted by the database when no attribute has to be read.
  def measure_relation(relation)
    return measure(load_records(relation)) if @field

    rows = relation.except(:includes, :order)
    calculation = @block[:calculation]
    return rows.joins(:conversation).distinct.count('conversations.contact_id') if calculation == 'writing_contacts'

    case calculation
    when 'resolved_count', 'confirmed_count' then completed(rows, calculation).count
    when 'resolved_percent', 'confirmed_percent'
      total = rows.count
      total.zero? ? nil : completed(rows, calculation).count * 100.0 / total
    else rows.count
    end
  end

  def completed(rows, calculation)
    calculation.start_with?('resolved') ? rows.resolved : rows.where(appointment_status: 'confirmed')
  end

  def count_records(records, calculation)
    return records.count(&:resolved?) if calculation == 'resolved_count'
    return records.count { |record| record.appointment_status == 'confirmed' } if calculation == 'confirmed_count'

    records.size
  end

  def attribute_measure(records)
    values = records.each_with_object([]) do |record, present|
      value = attribute_value(record)
      present << value unless value.nil?
    end
    operation = @block.fetch(:operation)
    return values.size if operation == 'count'
    return values.uniq.size if operation == 'distinct'
    return nil if values.empty?

    aggregate_values(values, operation)
  end

  def percentage(records, calculation)
    return nil if records.empty?

    numerator = records.count { |record| calculation == 'resolved_percent' ? record.resolved? : record.appointment_status == 'confirmed' }
    numerator * 100.0 / records.size
  end

  def aggregate_values(values, operation)
    case operation
    when 'checked_percent' then values.count(true) * 100.0 / values.size
    when 'sum' then values.sum
    when 'avg' then values.sum / values.size.to_f
    when 'min' then values.min
    when 'max' then values.max
    end
  end

  def attribute_value(record)
    return @calculations.record_value(@block[:calculation], record) if @block[:data_source] == 'calculated'

    value = record.custom_attributes[@field.fetch(:key)]
    parsed_attribute_value(value)
  end

  def parsed_attribute_value(value)
    return nil if value.nil? || value == '' || value == []
    return value unless %w[number currency percent date datetime].include?(@field.fetch(:type))
    return parse_custom_attribute_time(value)&.to_i if %w[date datetime].include?(@field[:type])

    CustomAttributes::NumericParser.parse(value)
  end

  def unit
    return attribute_unit if @field

    %w[resolved_percent confirmed_percent].include?(@block[:calculation]) ? 'percent' : 'count'
  end

  def attribute_unit
    return 'percent' if @block[:operation] == 'checked_percent'
    return 'count' if %w[count distinct].include?(@block[:operation])
    return 'percent' if @field[:type] == 'percent'

    @field[:unit].presence || @field.fetch(:type)
  end
end
