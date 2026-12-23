class Reports::PanelBlockRunner
  include Reports::PanelPopulation
  include Reports::PanelBlockPopulation
  include Reports::PanelBlockMeasurements
  include Reports::PanelBlockGroups

  MAX_RECORDS = 100_000
  RecordLimitExceeded = Class.new(StandardError)

  def initialize(panel:, widget:, account:, user:, timezone:)
    @panel = panel
    @widget = widget.with_indifferent_access
    @account = account
    @user = user
    @timezone = timezone
  end

  def calculate(since_time, exclusive_until, comparison: true)
    @block = @widget.fetch(:block)
    base = @widget.slice(:id, :type, :title)
    return base.merge(state: 'ready') if @block[:kind] == 'text'
    return base.merge(state: 'incomplete') unless complete?

    prepare_field
    return calculated_metric(base, since_time, exclusive_until, comparison: comparison) if @calculation_scope == 'metric'

    records = load_records(population(since_time...exclusive_until))
    preload_channels(records) if @block[:group] == 'channel'
    value = measure(records)
    points = grouped_points(records, since_time...exclusive_until)
    result = base.merge(state: result_state(records, value), value: value, points: points, unit: unit, samples: records.size)
    return result unless comparison

    result.merge(comparison_result(records, value, since_time, exclusive_until))
  end

  private

  def load_records(relation)
    records = relation.limit(MAX_RECORDS + 1).to_a
    raise RecordLimitExceeded if records.size > MAX_RECORDS

    records
  end

  def prepare_field
    @calculation_scope = nil
    @field = Reports::PanelBlockCatalog.new(account: @account).attributes.find { |field| field[:id] == @block[:attribute_id] }
    return unless @block[:data_source] == 'calculated'

    @calculations = Reports::PanelCalculations.new(account: @account, calculations: @panel.calculations)
    @calculations.validate
    @calculation_scope = @calculations.definition(@block[:calculation]).fetch('scope')
    result_type = @calculations.type(@block[:calculation])
    @field = result_type.merge(type: result_type[:unit], key: @block[:calculation])
  end

  def result_state(records, value)
    return 'empty' if records.empty?
    return 'ready' unless value.nil?

    @block[:data_source] == 'calculated' ? 'no_base' : 'empty'
  end

  def calculated_metric(base, since_time, exclusive_until, comparison:)
    runner = Reports::PanelMetricRunner.new(panel: @panel, widget: @widget, account: @account, user: @user, timezone: @timezone)
    result = runner.calculate(@block[:calculation], since_time, exclusive_until)
    previous = runner.calculate(@block[:calculation], *previous_period(since_time, exclusive_until))[:value] if comparison
    value = result[:value]
    base.merge(result).merge(state: value.nil? ? 'no_base' : 'ready', unit: @calculations.type(@block[:calculation])[:unit],
                             previous_value: previous, difference: value && previous ? value - previous : nil, trend: trend(value, previous),
                             series: [{ value: previous }, { value: value }])
  end

  def complete?
    calculation = @block[:data_source] == 'attributes' ? @block[:attribute_id] && @block[:operation] : @block[:calculation]
    calculation && (%w[number meter].include?(@block[:kind]) || @block[:group].present?)
  end

  def previous_period(since_time, exclusive_until)
    return [since_time.prev_month, since_time] if %w[this_month last_month].include?(@panel.date_preset)

    local_start = since_time.in_time_zone(@timezone)
    local_end = exclusive_until.in_time_zone(@timezone)
    days = @panel.date_preset == 'this_week' ? 7 : (local_end.to_date - local_start.to_date).to_i
    [local_start, local_end].map { |bound| (bound.to_date - days).in_time_zone(@timezone) }
  end

  def comparison_result(records, value, since_time, exclusive_until)
    previous = previous_value(since_time, exclusive_until)
    { trend: trend(value, previous), previous_value: previous, difference: value && previous ? value - previous : nil,
      series: number_series(records, since_time, exclusive_until) }
  end

  def previous_value(since_time, exclusive_until)
    previous_start, previous_end = previous_period(since_time, exclusive_until)
    measure_relation(population(previous_start...previous_end))
  end

  def trend(value, previous)
    return nil unless previous&.nonzero? && value

    (value - previous) / previous.to_f.abs * 100
  end

  def number_series(records, since_time, exclusive_until)
    return [] unless %w[number meter].include?(@block[:kind])

    grain = exclusive_until - since_time <= 2.days ? :hour : :day
    groups = records.group_by { |record| record_date(record).in_time_zone(@timezone).public_send("beginning_of_#{grain}").to_i }
    cursor = since_time.in_time_zone(@timezone).public_send("beginning_of_#{grain}")
    finish = series_finish(groups.keys, exclusive_until)
    series = []
    while cursor.to_i < finish
      series << { date: cursor.iso8601, value: measure(groups.fetch(cursor.to_i, [])) }
      cursor = grain == :hour ? cursor.advance(hours: 1) : cursor.advance(days: 1).beginning_of_day
    end
    series
  end

  # The line ends now, or at the last record when it is later: the future is not a drop to zero.
  def series_finish(starts, exclusive_until)
    [exclusive_until.to_i, [Time.current.to_i, *starts].max + 1].min
  end

  def preload_channels(records)
    conversations = records.filter_map { |record| record_conversation(record) }
    ActiveRecord::Associations::Preloader.new(records: conversations, associations: { inbox: :channel }).call
  end
end
