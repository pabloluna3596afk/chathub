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

  def resources(scope)
    scope.where(calendar_connection_calendar_id: calendars.select(:id))
  end

  def allowed?(calendar)
    calendars.exists?(id: calendar.id)
  end

  def authorize!(calendar)
    raise Pundit::NotAuthorizedError unless allowed?(calendar)
  end

  def event_allowed?(record)
    calendars = if record.calendar_service_id
                  Calendar::BookingResources.for_event(record).calendars
                else
                  [record.calendar_connection.connection_calendars.find_by!(external_id: record.external_calendar_id)]
                end
    calendars.all? { |calendar| allowed?(calendar) }
  end
end
