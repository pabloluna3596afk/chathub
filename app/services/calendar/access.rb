class Calendar::Access
  def initialize(account:, user:)
    @account = account
    @user = user
  end

  def calendars
    scope = CalendarConnectionCalendar.where(account_id: @account.id)
    return scope unless @user.is_a?(User)

    membership = @account.account_users.find_by!(user_id: @user.id)
    return scope if membership.administrator?

    members = CalendarMember.where(account_id: @account.id, user_id: @user.id).select(:calendar_connection_calendar_id)
    own = @account.calendar_resources.where(user_id: @user.id).select(:calendar_connection_calendar_id)
    scope.where(all_team_access: true).or(scope.where(id: members)).or(scope.where(id: own))
  end

  def booking_calendars
    scope = calendars
    @user && !@user.is_a?(User) ? scope.where(ai_enabled: true) : scope
  end

  def booking_allowed?(connection, calendar_id)
    booking_calendars.exists?(calendar_connection_id: connection.id, external_id: calendar_id)
  end

  def resources(scope)
    scope.where(calendar_connection_calendar_id: booking_calendars.select(:id))
  end

  def services(scope)
    allowed = booking_calendars.pluck(:id)
    scope.includes(:calendar_resources).select do |service|
      service.calendar_resources.group_by(&:kind_place?).values.all? do |group|
        group.any? { |resource| allowed.include?(resource.calendar_connection_calendar_id) }
      end
    end
  end

  def allowed?(calendar)
    calendars.exists?(id: calendar.id)
  end

  def authorize!(calendar)
    raise Pundit::NotAuthorizedError unless allowed?(calendar)
  end

  def authorize_booking!(calendar)
    authorize!(calendar)
    return if @user.nil? || @user.is_a?(User) || calendar.reload.ai_enabled?

    raise Integrations::GoogleCalendar::EventService::CalendarNotEnabled
  end

  def authorize_event!(record)
    raise Pundit::NotAuthorizedError if record && !event_allowed?(record)
  end

  # An appointment whose calendar row is gone (removed calendar, old primary id) is readable but never editable.
  def event_allowed?(record)
    calendars = event_calendars(record)
    calendars.present? && calendars.none?(&:nil?) && calendars.all? { |calendar| allowed?(calendar) }
  end

  private

  def event_calendars(record)
    return Calendar::BookingResources.for_event(record).calendars if record.calendar_service_id

    [record.calendar_connection.connection_calendars.find_by(external_id: record.external_calendar_id)]
  end
end
