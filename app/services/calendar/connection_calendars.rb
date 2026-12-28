class Calendar::ConnectionCalendars
  def initialize(connection:)
    @connection = connection
    @account = connection.account
  end

  def perform
    token = Integrations::GoogleCalendar::TokenService.new(connection: @connection).access_token
    Integrations::GoogleCalendar::Client.new(token).list_calendars.each do |calendar|
      record = @connection.connection_calendars.find_or_initialize_by(external_id: calendar.fetch('id'))
      record.assign_attributes(account: @account, summary: calendar['summary'].to_s, is_primary: calendar['primary'] == true)
      record.save!
    end
    prepare_first_calendar
  end

  private

  def prepare_first_calendar
    return unless @account.settings['calendar_setup']

    @account.with_lock do
      next if @account.calendar_resources.exists? || @account.settings.fetch('calendar_setup')['completed']

      calendar = @connection.connection_calendars.order(is_primary: :desc, id: :asc).first!
      calendar.update!(is_enabled: true, hour_start: 8, hour_end: 18, working_days: [1, 2, 3, 4, 5])
      resource = initial_resource(calendar)
      Calendar::ScheduleSettings.new(@account).register!(calendar)
      @account.calendar_services.active.find_each do |service|
        service.calendar_service_resources.create!(account: @account, calendar_resource: resource)
      end
    end
  end

  def initial_resource(calendar)
    place = @account.settings.fetch('calendar_setup').fetch('business_type') == 'spaces'
    @account.calendar_resources.create!(calendar_connection_calendar: calendar, kind: place ? 'place' : 'team',
                                        name: place ? calendar.summary : @connection.connected_by.available_name,
                                        user: place ? nil : @connection.connected_by)
  end
end
