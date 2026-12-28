class Calendar::WorkingSchedule
  def self.for(calendar)
    new(Calendar::ScheduleSettings.new(calendar.account).source(calendar))
  end

  def initialize(calendar)
    @calendar = calendar
  end

  def intervals(date, zone)
    return [] if @calendar.closed_dates.include?(date.iso8601)

    spans = if @calendar.weekly_intervals.empty?
              @calendar.works_on?(date.wday) ? [[@calendar.hour_start * 60, @calendar.hour_end * 60]] : []
            else
              @calendar.weekly_intervals.fetch(date.wday.to_s, [])
            end
    spans.map do |first, last|
      [at_minute(date, zone, first), at_minute(date, zone, last)]
    end
  end

  def contains?(first, last, zone)
    local = first.in_time_zone(zone)
    intervals(local.to_date, zone).any? { |opening, closing| first >= opening && last <= closing }
  end

  def valid?
    valid_weekly? && valid_closed_dates?
  end

  private

  def valid_weekly?
    weekly = @calendar.weekly_intervals
    weekly.is_a?(Hash) && (weekly.keys - %w[0 1 2 3 4 5 6]).empty? && weekly.values.all? { |spans| valid_spans?(spans) }
  end

  def valid_closed_dates?
    dates = @calendar.closed_dates
    dates.is_a?(Array) && dates.uniq == dates && dates.all? { |date| date.is_a?(String) && Date.iso8601(date).iso8601 == date }
  rescue Date::Error
    false
  end

  def at_minute(date, zone, minute)
    return zone.local(date.next_day.year, date.next_day.month, date.next_day.day) if minute == 1440

    zone.local(date.year, date.month, date.day, minute / 60, minute % 60)
  end

  def valid_spans?(spans)
    return false unless spans.is_a?(Array)

    previous_end = 0
    spans.all? do |span|
      valid = valid_span?(span) && span.first >= previous_end
      previous_end = span.last if valid
      valid
    end
  end

  def valid_span?(span)
    span.is_a?(Array) && span.length == 2 && span.all?(Integer) && span.first >= 0 && span.last <= 1440 && span.last > span.first
  end
end
