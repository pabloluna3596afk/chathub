class Api::V1::Accounts::Integrations::CalendarAiPreviewsController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?
  before_action :ensure_calendar_feature

  def create
    attributes = preview_params
    calendar = preview_calendar(attributes.delete(:calendar_id))
    return render json: { error: 'calendar_ai_off' }, status: :unprocessable_entity if calendar && !(calendar.is_enabled && calendar.ai_enabled)

    result = Captain::AppointmentPreview.new(account: Current.account, user: Current.user).perform(
      attributes: attributes.slice(*Captain::AppointmentSelection::KEYS), calendar: calendar,
      **attributes.except(*Captain::AppointmentSelection::KEYS)
    )
    render json: result
  rescue Integrations::GoogleCalendar::EventService::InvalidRange
    render json: { error: 'invalid_input' }, status: :unprocessable_entity
  end

  private

  def ensure_calendar_feature
    render json: { error: 'feature_disabled' }, status: :forbidden unless Current.account.feature_enabled?('calendar_integration')
  end

  def preview_calendar(id)
    return unless id

    calendar = CalendarConnectionCalendar.where(account_id: Current.account.id).find(id)
    Calendar::Access.new(account: Current.account, user: Current.user).authorize!(calendar)
    calendar
  end

  def preview_params
    attributes = typed_params(calendar_id: :id, calendar_service_id: :id, calendar_resource_id: :id, calendar_place_id: :id,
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
