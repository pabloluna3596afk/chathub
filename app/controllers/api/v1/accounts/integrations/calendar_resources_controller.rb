class Api::V1::Accounts::Integrations::CalendarResourcesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  def index
    records = Current.account.calendar_resources.order(:id)
    payload = if Current.account_user.administrator?
                records.map { |record| resource_payload(record) }
              else
                records.active.includes(:calendar_services).map do |record|
                  record.as_json(only: [:id, :name, :kind, :active])
                        .merge('calendar_service_ids' => record.calendar_services.select(&:active?).map(&:id))
                end
              end
    render json: { payload: payload }
  end

  def create
    record = Current.account.calendar_resources.create!(resource_params)
    render json: { payload: resource_payload(record) }, status: :created
  end

  def update
    record = Current.account.calendar_resources.find(record_id)
    record.update!(resource_params)
    render json: { payload: resource_payload(record) }
  end

  def destroy
    record = Current.account.calendar_resources.find(record_id)
    record.update!(active: false)
    render json: { payload: resource_payload(record) }
  end

  private

  def resource_params
    attributes = typed_params(name: String, kind: String, calendar_connection_calendar_id: :id,
                              user_id: :optional_id, phone_number: String, email: String, active: :boolean)
    if attributes.key?('calendar_connection_calendar_id')
      Current.account.calendar_connections.joins(:connection_calendars)
             .find_by!(calendar_connection_calendars: { id: attributes['calendar_connection_calendar_id'], account_id: Current.account.id })
    end
    Current.account.account_users.find_by!(user_id: attributes['user_id']) if attributes['user_id']
    attributes
  end
end
