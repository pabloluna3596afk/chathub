class Api::V1::Accounts::Integrations::CalendarExternalNoticesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?

  def show
    resource = Current.account.calendar_resources.find(record_id)
    render json: payload(resource)
  end

  def update
    resource = Current.account.calendar_resources.find(record_id)
    attributes = typed_params(external_inbox_id: :optional_id, external_notices_enabled: :boolean,
                              external_paid_templates: :boolean, external_daily_agenda: :boolean)
    resource.update!(attributes)
    render json: payload(resource)
  end

  private

  def record_id
    value = params[:calendar_resource_id]
    raise ArgumentError unless value.is_a?(String) && value.match?(/\A[1-9]\d*\z/)

    value
  end

  def payload(resource)
    templates = Calendar::ExternalNotices::Templates
    { settings: resource.attributes.slice('external_inbox_id', 'external_notices_enabled', 'external_paid_templates', 'external_daily_agenda'),
      cost_notice: templates.text('cost', Current.account),
      deliveries: resource.external_notices.order(id: :desc).limit(10).as_json(only: [:id, :kind, :status, :answer, :external_error, :created_at]),
      drafts: templates::NAMES.keys.map { |kind| templates.definition(kind, Current.account) } }
  end
end
