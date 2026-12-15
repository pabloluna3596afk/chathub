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

    @field = Reports::PanelBlockCatalog.new(account: @account).attributes.find { |field| field[:id] == @block[:attribute_id] }
    records = population(since_time...exclusive_until).to_a
    value = measure(records)
    base.merge(state: records.empty? || value.nil? ? 'empty' : 'ready', value: value, points: grouped_points(records),
               trend: trend(value, since_time, exclusive_until), unit: unit, samples: records.size)
  end

  private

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
