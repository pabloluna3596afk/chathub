class Reports::PanelPopulationPivotService < Reports::PanelPivotService
  def initialize(widget:, account:, conversations:, resolutions:, timezone:)
    super(widget: widget, account: account, conversations: conversations, resolutions: resolutions, timezone_offset: 0)
    @dimension = Reports::PanelPopulationPivotDimension.new(account: account, pivot: @pivot, timezone: timezone,
                                                            date_attribute: widget[:date_attribute]&.delete_prefix('ca:'))
  end

  def perform
    result = super
    result.merge(state: 'ready', omitted_categories: @dimension.omitted_categories || 0, totals_scope: 'population',
                 shown_count: result[:rows].size, total_known: true, truncated: result[:rows].size < result[:total_count])
  end
end
