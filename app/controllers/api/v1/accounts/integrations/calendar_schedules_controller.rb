class Api::V1::Accounts::Integrations::CalendarSchedulesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?

  FIELDS = %w[id calendar_connection_id external_id summary is_enabled weekly_intervals closed_dates hour_start hour_end working_days].freeze

  def index
    calendars = CalendarConnectionCalendar.where(account_id: Current.account.id,
                                                 calendar_connection_id: Current.account.calendar_connections.active.select(:id)).order(:id)
    render json: { payload: calendars.map { |record| schedule_payload(record) } }
  end

  def show
    render json: { payload: schedule_payload }
  end

  def update
    weekly = params[:weekly_intervals]
    closed = params[:closed_dates]
    if (params.key?(:weekly_intervals) && !weekly.is_a?(ActionController::Parameters)) ||
       (params.key?(:closed_dates) && !closed.is_a?(Array))
      raise Whatsapp::TemplateComponentsBuilder::Invalid, 'invalid_input'
    end

    attributes = {}
    attributes[:weekly_intervals] = weekly.to_unsafe_h if params.key?(:weekly_intervals)
    attributes[:closed_dates] = closed if params.key?(:closed_dates)
    calendar.update!(attributes)
    render json: { payload: schedule_payload }
  end

  private

  def calendar
    @calendar ||= CalendarConnectionCalendar.where(account_id: Current.account.id).find(record_id)
  end

  def schedule_payload(record = calendar)
    record.attributes.slice(*FIELDS)
  end
end
