class Api::V1::Accounts::Integrations::CalendarExternalNoticesController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?
  before_action :ensure_calendar_feature

  def show
    resource = Current.account.calendar_resources.find(record_id)
    render json: payload(resource)
  end

  def update
    resource = Current.account.calendar_resources.find(record_id)
    attributes = typed_params(external_inbox_id: :optional_id, external_notices_enabled: :boolean,
                              external_paid_templates: :boolean, external_daily_agenda: :boolean, external_daily_agenda_minute: Integer)
    resource.update!(attributes)
    render json: payload(resource)
  end

  private

  def ensure_calendar_feature
    render json: { error: 'feature_disabled' }, status: :forbidden unless Current.account.feature_enabled?('calendar_integration')
  end

  def record_id
    value = params[:calendar_resource_id]
    raise ArgumentError unless value.is_a?(String) && value.match?(/\A[1-9]\d*\z/)

    value
  end

  def payload(resource)
    templates = Calendar::ExternalNotices::Templates
    { settings: resource.attributes.slice('external_inbox_id', 'external_notices_enabled', 'external_paid_templates',
                                          'external_daily_agenda', 'external_daily_agenda_minute'),
      cost_notice: templates.text('cost', Current.account),
      inboxes: Current.account.inboxes.where(channel_type: 'Channel::Whatsapp',
                                             channel_id: Current.account.whatsapp_channels.where(provider: 'whatsapp_cloud').select(:id))
                      .as_json(only: [:id, :name]),
      deliveries: resource.external_notices.order(id: :desc).limit(10).as_json(only: [:id, :kind, :status, :answer, :external_error, :created_at]),
      drafts: templates::NAMES.keys.map { |kind| draft_payload(resource, kind) } }
  end

  def draft_payload(resource, kind)
    definition = Calendar::ExternalNotices::Templates.definition(kind, Current.account)
    definition.merge(kind: kind, status: draft_status(resource.external_inbox&.channel, definition, kind))
  end

  def draft_status(channel, definition, kind)
    return 'NOT_SUBMITTED' unless channel
    return 'APPROVED' if Calendar::ExternalNotices::Templates.approved?(channel, kind)

    identity = definition.stringify_keys.slice('name', 'language')
    existing = Array(channel.message_templates).find do |item|
      item.slice('name', 'language') == identity
    end
    return 'NOT_SUBMITTED' unless existing

    existing.fetch('status') == 'APPROVED' ? 'DIFFERENT' : existing.fetch('status')
  end
end
