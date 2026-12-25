module InboxProactiveAlertSettings
  extend ActiveSupport::Concern

  included do
    # InboxesController defines both actions.
    before_action :validate_proactive_alert_settings, only: [:create, :update] # rubocop:disable Rails/LexicallyScopedActionFilter
  end

  private

  def validate_proactive_alert_settings
    return unless params.key?(:proactive_alerts)

    requested = params[:proactive_alerts]
    requested = requested.to_unsafe_h if requested.is_a?(ActionController::Parameters)
    whatsapp = @inbox ? @inbox.proactive_alert_whatsapp? : params.dig(:channel, :type) == 'whatsapp'
    return if InboxProactiveAlerts.valid_settings?(requested, whatsapp: whatsapp)

    render json: { error: I18n.t('errors.inbox.proactive_alerts.invalid') }, status: :unprocessable_entity
  end
end
