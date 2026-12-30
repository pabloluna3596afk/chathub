class Api::V1::Accounts::Integrations::CalendarAvailabilityController < Api::V1::Accounts::Integrations::CalendarController
  def index
    validate_query!
    result = Calendar::ServiceAvailability.new(account: Current.account, user: Current.user).perform(
      service_id: params.require(:calendar_service_id), person_id: params[:calendar_resource_id], place_id: params[:calendar_place_id],
      from: params[:from], to: params[:to]
    )
    render json: result
  rescue StandardError => e
    render_calendar_error(e)
  end

  private

  def validate_query!
    [:calendar_service_id, :calendar_resource_id, :calendar_place_id].each do |key|
      next unless params.key?(key)
      raise Integrations::GoogleCalendar::EventService::InvalidRange unless params[key].is_a?(String) && params[key].match?(/\A[1-9]\d*\z/)
    end
    raise Integrations::GoogleCalendar::EventService::InvalidRange unless [:from, :to].all? { |key| params[key].is_a?(String) }
  end
end
