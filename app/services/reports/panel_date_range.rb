class Reports::PanelDateRange
  MAX_RANGE_DAYS = 366

  def self.timezone(account)
    ActiveSupport::TimeZone[account.reporting_timezone.presence || Time.zone.name]
  end
end
