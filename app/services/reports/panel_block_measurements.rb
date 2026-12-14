module Reports::PanelBlockMeasurements
  private

  def measure(records)
    calculation = @block[:calculation]
    return records.map { |record| record.conversation.contact_id }.uniq.size if calculation == 'writing_contacts'
    return percentage(records, calculation) if %w[resolved_percent confirmed_percent].include?(calculation)
    return records.size unless @field

    attribute_measure(records)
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
    value = record.custom_attributes[@field.fetch(:key)]
    return nil if value.nil? || value == '' || value == []
    return value unless %w[number currency percent date datetime].include?(@field.fetch(:type))
    return parse_custom_attribute_time(value)&.to_i if %w[date datetime].include?(@field[:type])

    CustomAttributes::NumericParser.parse(value)
  end

  def unit
    return 'percent' if %w[resolved_percent confirmed_percent].include?(@block[:calculation]) || @block[:operation] == 'checked_percent'
    return 'count' unless @field && %w[count distinct].exclude?(@block[:operation])
    return 'percent' if @field[:type] == 'percent'

    @field[:unit].presence || @field.fetch(:type)
  end
end
