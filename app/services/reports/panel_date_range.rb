class Reports::PanelDateRange
  MAX_RANGE_DAYS = 366

  def self.timezone(account)
    account.timezone
  end
end
