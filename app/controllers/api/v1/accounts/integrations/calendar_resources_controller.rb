class Api::V1::Accounts::Integrations::CalendarResourcesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  def index
    records = Calendar::Access.new(account: Current.account, user: Current.user)
                              .resources(Current.account.calendar_resources).includes(:user).order(:id)
    payload = if Current.account_user.administrator?
                records.map { |record| resource_payload(record).merge('thumbnail' => resource_thumbnail(record)) }
              else
                records.active.includes(:calendar_services).map { |record| member_resource_payload(record) }
              end
    render json: { payload: payload }
  end

  def create
    record = Current.account.with_lock do
      resource = Current.account.calendar_resources.create!(resource_params)
      Calendar::ScheduleSettings.new(Current.account).register!(resource.calendar_connection_calendar)
      resource
    end
    render json: { payload: resource_payload(record) }, status: :created
  end

  def provision
    attributes = typed_params(name: String, kind: String, user_id: :optional_id, phone_number: String, email: String)
    record = Calendar::ResourceProvisioner.new(account: Current.account, connection: provisioning_connection,
                                               request_id: params[:request_id], attributes: attributes).perform
    render json: { payload: resource_payload(record) }, status: :created
  rescue Calendar::ResourceProvisioner::Pending, Integrations::GoogleCalendar::Client::Error, Timeout::Error, SocketError
    render json: { error: 'calendar_creation_pending' }, status: :unprocessable_entity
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

  def member_resource_payload(record)
    data = record.as_json(only: [:id, :name, :kind, :active])
    data['calendar_service_ids'] = record.calendar_services.select(&:active?).map(&:id)
    thumbnail = resource_thumbnail(record)
    data['thumbnail'] = thumbnail if thumbnail.present?
    data
  end

  def resource_thumbnail(record)
    record.user&.avatar_url
  end

  def provisioning_connection
    request_id = params[:request_id]
    pattern = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
    raise ArgumentError unless request_id.is_a?(String) && request_id.match?(pattern) && valid_type?(params[:connection_id], :id)

    Current.account.calendar_connections.active.find(params[:connection_id])
  end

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
