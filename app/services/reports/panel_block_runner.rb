class Reports::PanelBlockRunner
  include Reports::PanelPopulation
  include Reports::PanelBlockPopulation
  include Reports::PanelBlockMeasurements
  include Reports::PanelBlockGroups

  def initialize(panel:, widget:, account:, user:, timezone:)
    @panel = panel
    @widget = widget.with_indifferent_access
    @account = account
    @user = user
    @timezone = timezone
  end

  def calculate(since_time, exclusive_until)
    @block = @widget.fetch(:block)
    base = @widget.slice(:id, :type, :title)
    return base.merge(state: 'ready') if @block[:kind] == 'text'
    return base.merge(state: 'incomplete') unless complete?

    prepare_field
    return calculated_metric(base, since_time, exclusive_until) if @calculation_scope == 'metric'

    records = population(since_time...exclusive_until).to_a
    value = measure(records)
    base.merge(state: result_state(records, value), value: value, points: grouped_points(records),
               trend: trend(value, since_time, exclusive_until), unit: unit, samples: records.size)
  end

  private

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

  def calculated_metric(base, since_time, exclusive_until)
    result = Reports::PanelMetricRunner.new(panel: @panel, widget: @widget, account: @account, user: @user, timezone: @timezone)
                                       .calculate(@block[:calculation], since_time, exclusive_until)
    base.merge(result).merge(state: result[:value].nil? ? 'no_base' : 'ready', unit: @calculations.type(@block[:calculation])[:unit])
  end

  def complete?
    calculation = @block[:data_source] == 'attributes' ? @block[:attribute_id] && @block[:operation] : @block[:calculation]
    calculation && (%w[number meter].include?(@block[:kind]) || @block[:group].present?)
  end

  def trend(value, since_time, exclusive_until)
    previous_start = if %w[this_month last_month].include?(@panel.date_preset)
                       since_time.prev_month
                     else
                       since_time - (exclusive_until - since_time)
                     end
    previous = measure(population(previous_start...since_time).to_a)
    return nil unless previous&.nonzero? && value

    (value - previous) / previous.to_f.abs * 100
  end
end
