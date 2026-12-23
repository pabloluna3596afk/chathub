class Reports::PanelCalendarRange
  ROLLING_PERIOD_DAYS = { 'last_7_days' => 7, 'last_30_days' => 30 }.freeze

  def self.resolve(definition, timezone:, now:)
    zone = ActiveSupport::TimeZone[timezone]
    if definition.fetch('date_preset') == 'custom'
      first, last = definition.values_at('custom_since', 'custom_until').map { |value| zone.at(value).to_date }
    else
      today = now.in_time_zone(zone).to_date
      first, last = relative_days(today, definition.fetch('date_preset'))
    end
    # Each bound is resolved on its own: midnight does not exist on some daylight-saving days.
    [first, last + 1].map { |day| zone.local(day.year, day.month, day.day) }
  end

  def self.relative_days(today, preset)
    days = ROLLING_PERIOD_DAYS[preset]
    return [today - (days - 1), today] if days

    case preset
    when 'today' then [today, today]
    when 'yesterday' then [today - 1, today - 1]
    when 'this_week' then [today.beginning_of_week(:monday), today]
    when 'this_month' then [today.beginning_of_month, today.end_of_month]
    when 'last_month' then [today.prev_month.beginning_of_month, today.prev_month.end_of_month]
    end
  end
end
