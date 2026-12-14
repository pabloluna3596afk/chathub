class Reports::PanelWidgetRunner < Reports::PanelRunnerService
  include Reports::PanelPopulation
  include Reports::PanelMeasurements

  def initialize(panel:, widget:, account:, user:, timezone:)
    super(panel: panel, account: account, user: user)
    @widget = widget.with_indifferent_access
    @timezone = timezone
  end

  def calculate(since_time, exclusive_until)
    if @widget[:type] == 'block'
      return Reports::PanelBlockRunner.new(panel: @panel, widget: @widget, account: @account, user: @user, timezone: @timezone)
                                      .calculate(since_time, exclusive_until)
    end

    until_time = exclusive_until - Rational(1, 1_000_000)
    result = case @widget.fetch(:type)
             when 'metric' then build_metric_widget(@widget, since_time, until_time)
             when 'chart' then build_chart_widget(@widget, since_time, until_time)
             when 'table' then build_table_widget(@widget, since_time, until_time)
             end
    result.merge(excluded_dates: @excluded_dates || 0, unit: measurement_unit)
  end

  private

  def series_state(points, operation)
    %w[average avg min max].include?(operation.to_s) && points.all? { |point| point[:value].nil? } ? 'empty' : 'ready'
  end

  def measurement_unit
    return 'records' if @widget[:type] == 'table'

    return Reports::PanelCapabilities.new(account: @account).metric_capability(@widget[:metric])[:unit] unless aggregation_source?(@widget)
    return 'count' if @widget[:aggregation_op] == 'count'

    entity = @widget.fetch(:aggregation_entity, 'conversations').delete_suffix('s')
    field = @widget[:aggregation_field].to_s.delete_prefix('ca:')
    definition = @account.custom_attribute_definitions.find_by!(attribute_model: "#{entity}_attribute", attribute_key: field)
    definition.analytics_unit.presence || definition.attribute_display_type
  end

  def build_detail_table_widget(widget, since_time, until_time)
    result = super
    result.merge(state: 'ready', shown_count: result[:rows].size, total_known: true, totals_scope: 'shown_rows',
                 explored_limit: widget[:table_kind] == 'contacts' ? SavedReportPanel::DETAIL_CONTACTS_LIMIT * 20 : nil)
  end

  def build_table_widget(widget, since_time, until_time)
    return super unless widget[:table_kind] == 'pivot'

    Reports::PanelPopulationPivotService.new(
      widget: widget, account: @account, timezone: @timezone,
      conversations: filtered_conversations_scope(since_time, until_time), resolutions: resolution_events_scope(since_time, until_time)
    ).perform
  end
end
