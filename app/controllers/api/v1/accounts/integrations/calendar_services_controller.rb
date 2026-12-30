class Api::V1::Accounts::Integrations::CalendarServicesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  def index
    services = Current.account.calendar_services
    services = services.active unless Current.account_user.administrator?
    services = services.includes(:calendar_resources).order(:id)
    services = Calendar::Access.new(account: Current.account, user: Current.user).services(services) unless Current.account_user.administrator?
    render json: { payload: services.map { |record| payload(record) } }
  end

  def create
    record = Current.account.calendar_services.new
    save_service(record)
    render json: { payload: payload(record) }, status: :created
  end

  def update
    record = Current.account.calendar_services.find(record_id)
    save_service(record)
    render json: { payload: payload(record) }
  end

  def destroy
    record = Current.account.calendar_services.find(record_id)
    record.update!(active: false)
    render json: { payload: payload(record) }
  end

  private

  def payload(record)
    resources = Calendar::Access.new(account: Current.account, user: Current.user).resources(record.calendar_resources)
    resources = resources.select(&:active?) unless Current.account_user.administrator?
    resource_payload(record).merge('calendar_resource_ids' => resources.map(&:id))
  end

  def save_service(record)
    attributes = typed_params(name: String, duration_minutes: Integer, buffer_minutes: Integer, selection_mode: String,
                              min_notice_minutes: Integer, booking_window_days: Integer, active: :boolean)
    ids = resource_ids
    record.with_lock do
      record.update!(attributes)
      if ids
        record.calendar_service_resources.where.not(calendar_resource_id: ids).destroy_all
        ids.each do |id|
          record.calendar_service_resources.find_or_create_by!(calendar_resource_id: id) { |link| link.account = Current.account }
        end
      end
    end
  end

  def resource_ids
    return unless params.key?(:calendar_resource_ids)

    ids = params[:calendar_resource_ids]
    unless ids.is_a?(Array) && ids.uniq == ids && ids.all? { |id| valid_type?(id, :id) }
      raise Whatsapp::TemplateComponentsBuilder::Invalid, 'invalid_input'
    end

    ids.each { |id| Current.account.calendar_resources.find(id) }
  end
end
