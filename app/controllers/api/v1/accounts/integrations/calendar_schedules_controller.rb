class Api::V1::Accounts::Integrations::CalendarSchedulesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?

  FIELDS = %w[id calendar_connection_id external_id summary is_enabled weekly_intervals closed_dates hour_start hour_end working_days].freeze

  def index
    calendars = CalendarConnectionCalendar.where(account_id: Current.account.id,
                                                 calendar_connection_id: Current.account.calendar_connections.active.select(:id)).order(:id)
    render json: { payload: calendars.map { |record| schedule_payload(record) }, general: settings.general }
  end

  def show
    render json: { payload: schedule_payload }
  end

  def update
    name = params[:display_name]
    raise ArgumentError if name.is_a?(String) && name.strip.empty?

    attributes = schedule_attributes
    if params[:id] == 'general'
      raise ArgumentError if params.key?(:inherit_general)

      settings.update_general!(attributes.stringify_keys)
      render json: { payload: settings.general }
    else
      update_calendar_settings!(attributes)
      render json: { payload: schedule_payload }
    end
  end

  private

  def schedule_attributes
    weekly = params[:weekly_intervals]
    closed = params[:closed_dates]
    raise ArgumentError if params.key?(:weekly_intervals) && !weekly.is_a?(ActionController::Parameters)
    raise ArgumentError if params.key?(:closed_dates) && !closed.is_a?(Array)

    attributes = {}
    attributes[:weekly_intervals] = weekly.to_unsafe_h if params.key?(:weekly_intervals)
    attributes[:closed_dates] = closed if params.key?(:closed_dates)
    attributes
  end

  def update_calendar_settings!(attributes)
    access = typed_params(all_team_access: :boolean, ai_enabled: :boolean, display_name: String)
    ids = calendar_member_ids
    Current.account.with_lock do
      calendar.update!(access) if access.any?
      if ids
        calendar.calendar_members.where.not(user_id: ids).destroy_all
        ids.each { |id| calendar.calendar_members.find_or_create_by!(user_id: id) { |member| member.account = Current.account } }
      end
      update_calendar!(attributes) if attributes.any? || params.key?(:inherit_general)
    end
  end

  def calendar_member_ids
    return unless params.key?(:member_ids)

    ids = params[:member_ids]
    raise ArgumentError unless ids.is_a?(Array)
    raise ArgumentError unless ids.uniq == ids

    ids.each { |id| raise ArgumentError unless valid_type?(id, :id) }
    raise ArgumentError unless Current.account.account_users.where(user_id: ids).count == ids.size

    ids
  end

  def update_calendar!(attributes)
    inherit = params.fetch(:inherit_general, false)
    raise ArgumentError unless [true, false].include?(inherit) && (!inherit || attributes.empty?)

    settings.update_calendar!(calendar, attributes, inherit: inherit)
  end

  def calendar
    @calendar ||= CalendarConnectionCalendar.where(account_id: Current.account.id).find(record_id)
  end

  def schedule_payload(record = calendar)
    inherited = settings.inherits?(record)
    hours = inherited ? settings.general : record.attributes.slice(*Calendar::ScheduleSettings::FIELDS)
    record.attributes.slice(*FIELDS).merge(hours).merge(
      'inherits_general' => inherited, 'all_team_access' => record.all_team_access,
      'ai_enabled' => record.ai_enabled, 'member_ids' => record.calendar_members.order(:user_id).pluck(:user_id),
      'summary' => record.display_name.presence || record.summary
    )
  end

  def settings
    @settings ||= Calendar::ScheduleSettings.new(Current.account)
  end
end
