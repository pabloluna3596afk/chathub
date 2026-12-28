class Calendar::ScheduleSettings
  FIELDS = %w[weekly_intervals closed_dates hour_start hour_end working_days].freeze
  Value = Struct.new(*FIELDS.map(&:to_sym), keyword_init: true) do
    def works_on?(day)
      working_days.include?(day)
    end
  end

  def initialize(account)
    @account = account
  end

  def general
    configuration['general'] || defaults
  end

  def inherits?(calendar)
    return configuration.fetch('overrides').exclude?(calendar.id) if configuration['general']

    calendar.attributes.slice(*FIELDS) == general
  end

  def source(calendar)
    return calendar unless configuration['general'] && inherits?(calendar)

    Value.new(**general.symbolize_keys)
  end

  def update_general!(attributes)
    @account.with_lock do
      current = general.merge(attributes)
      candidate = Value.new(**current.symbolize_keys)
      raise ArgumentError unless Calendar::WorkingSchedule.new(candidate).valid?

      persist!(current, overrides)
    end
  end

  def update_calendar!(calendar, attributes, inherit:)
    @account.with_lock do
      hours = general
      custom = overrides
      calendar.update!(attributes) unless inherit
      inherit ? custom.delete(calendar.id) : custom.push(calendar.id)
      persist!(hours, custom.uniq)
    end
  end

  def register!(calendar)
    update_calendar!(calendar, {}, inherit: true)
  end

  private

  def configuration
    @account.settings.fetch('calendar_schedule', {})
  end

  def defaults
    first = CalendarConnectionCalendar.where(account_id: @account.id, is_enabled: true,
                                             calendar_connection_id: @account.calendar_connections.active.select(:id)).order(:id).first
    if first
      first.attributes.slice(*FIELDS)
    else
      {
        'weekly_intervals' => {}, 'closed_dates' => [], 'hour_start' => 8, 'hour_end' => 18, 'working_days' => [1, 2, 3, 4, 5]
      }
    end
  end

  def overrides
    return configuration.fetch('overrides').dup if configuration['general']

    CalendarConnectionCalendar.where(account_id: @account.id).reject { |calendar| inherits?(calendar) }.map(&:id)
  end

  def persist!(hours, custom)
    @account.update!(settings: @account.settings.merge('calendar_schedule' => { 'general' => hours, 'overrides' => custom }))
  end
end
