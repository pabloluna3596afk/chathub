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
    attributes = schedule_attributes
    if params[:id] == 'general'
      raise ArgumentError if params.key?(:inherit_general)

      settings.update_general!(attributes.stringify_keys)
      render json: { payload: settings.general }
    else
      update_calendar!(attributes)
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
    record.attributes.slice(*FIELDS).merge(hours).merge('inherits_general' => inherited)
  end

  def settings
    @settings ||= Calendar::ScheduleSettings.new(Current.account)
  end
end
