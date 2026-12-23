class Reports::PanelMetricRunner
  def initialize(panel:, widget:, account:, user:, timezone:)
    @calculations = Reports::PanelCalculations.new(account: account, calculations: panel.calculations)
    @calculations.validate
    @panel = panel
    @widget = widget
    @account = account
    @user = user
    @timezone = timezone
    @cache = {}
  end

  def calculate(id, since_time, exclusive_until)
    @cache[[id, since_time, exclusive_until]] ||= begin
      expression = @calculations.definition(id).fetch('expression')
      left, right = %w[left right].map { |key| operand(expression.fetch(key), since_time, exclusive_until) }
      operator = expression.fetch('operator')
      { value: Reports::PanelCalculations.apply(operator, left[:value], right[:value]), points: grouped_points(left, right, operator) }
    end
  end

  private

  def grouped_points(left, right, operator)
    keys = (left.fetch(:points, []) + right.fetch(:points, [])).uniq { |point| point[:key] }
    keys.map do |point|
      values = [left, right].map { |result| point_value(result, point[:key]) }
      point.merge(value: Reports::PanelCalculations.apply(operator, *values))
    end
  end

  def point_value(result, key)
    return result[:value] if result[:constant]

    result.fetch(:points, []).find { |item| item[:key] == key }&.fetch(:value)
  end

  def operand(value, since_time, exclusive_until)
    return calculate(value.fetch('ref'), since_time, exclusive_until) if value.key?('ref')
    return { value: value.fetch('value'), constant: true } if value.key?('value')

    if value.key?('aggregate')
      aggregate = value.fetch('aggregate')
      changes = { data_source: 'calculated', calculation: aggregate.fetch('ref'), operation: aggregate.fetch('operation') }
    else
      metric = value.fetch('metric')
      changes = { data_source: Reports::PanelCalculations::METRICS.fetch(metric), calculation: metric, operation: nil }
    end
    block = @widget.fetch(:block).merge(changes).merge(attribute_id: nil)
    widget = @widget.merge(block: block)
    Reports::PanelBlockRunner.new(panel: @panel, widget: widget, account: @account, user: @user, timezone: @timezone)
                             .calculate(since_time, exclusive_until, comparison: false)
  end
end
