class Webhooks::TwilioEventsJob < ApplicationJob
  # A customer's WhatsApp message is answered by people or by Captain, so it does not wait behind the `low` queue.
  # SMS keeps the old queue.
  queue_as { arguments.first.to_h.with_indifferent_access[:From].to_s.start_with?('whatsapp:') ? :medium : :low }

  def perform(params = {})
    # Skip processing if Body parameter, MediaUrl0, or location data is not present
    # This is to skip processing delivery events being delivered to this endpoint
    return if params[:Body].blank? && params[:MediaUrl0].blank? && !valid_location_message?(params)

    ::Twilio::IncomingMessageService.new(params: params).perform
  end

  private

  def valid_location_message?(params)
    params[:MessageType] == 'location' && params[:Latitude].present? && params[:Longitude].present?
  end
end
