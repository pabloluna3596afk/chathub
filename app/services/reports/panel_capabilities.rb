class Reports::PanelCapabilities
  GRANULARITIES = %w[day week month].freeze
  NUMERIC_TYPES = %w[number currency percent].freeze
  DATE_TYPES = %w[date datetime].freeze

  def initialize(account:)
    @account = account
  end

  def perform
    {
      schema_version: 2,
      blocks: Reports::PanelBlockCatalog.new(account: @account).perform,
      execution_enabled: true,
      date_presets: SavedReportPanel::DATE_PRESETS,
      limits: { widgets: SavedReportPanel::MAX_WIDGETS, filters: SavedReportPanel::MAX_FILTERS,
                panels: SavedReportPanel::MAX_PER_ACCOUNT, range_days: Reports::PanelDateRange::MAX_RANGE_DAYS }
    }
  end
end
