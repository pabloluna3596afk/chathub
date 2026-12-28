class Api::V1::Accounts::Integrations::CalendarAiPreviewsController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?

  def create
    attributes = preview_params
    result = Captain::AppointmentPreview.new(account: Current.account, user: Current.user).perform(
      attributes: attributes.slice(*Captain::AppointmentSelection::KEYS), **attributes.except(*Captain::AppointmentSelection::KEYS)
    )
    render json: result
  rescue Integrations::GoogleCalendar::EventService::InvalidRange
    render json: { error: 'invalid_input' }, status: :unprocessable_entity
  end

  private

  def preview_params
    attributes = typed_params(calendar_service_id: :id, calendar_resource_id: :id, calendar_place_id: :id,
                              from: String, to: String, start: String, operation: String, calendar_event_id: :id).symbolize_keys
    operation = attributes.fetch(:operation, 'book')
    raise ArgumentError unless %w[book reschedule cancel].include?(operation)

    required = operation == 'cancel' ? [:calendar_event_id] : [:from, :to]
    required << :calendar_event_id if operation == 'reschedule'
    raise ArgumentError unless required.all? { |key| attributes.key?(key) }

    validate_preview_range!(attributes) unless operation == 'cancel'
    attributes
  end

  def validate_preview_range!(attributes)
    zone = Integrations::GoogleCalendar::Timezone.for(Current.account)
    first = Integrations::GoogleCalendar::Timezone.parse(attributes[:from], zone: zone)
    last = Integrations::GoogleCalendar::Timezone.parse(attributes[:to], zone: zone)
    raise ArgumentError unless last > first && last - first <= Calendar::ServiceAvailability::MAX_RANGE
  end
end
