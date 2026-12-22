module AccountProactiveAlertSettings
  PERMITTED_PARAMS = {
    proactive_alerts: [:enabled, :whatsapp_window_minutes, :unanswered_hours, :escalate, :start_hour, :end_hour, { working_days: [] }]
  }.freeze

  private

  def validate_proactive_alerts_setting
    return unless params.key?(:proactive_alerts)

    requested = params[:proactive_alerts]
    requested = requested.to_unsafe_h if requested.is_a?(ActionController::Parameters)
    return if requested.is_a?(Hash) && AccountProactiveAlerts.valid_settings?(@account.proactive_alert_settings.merge(requested))

    render json: { error: I18n.t('errors.account.proactive_alerts.invalid') }, status: :unprocessable_entity
  end

  def merge_proactive_alert_settings(permitted)
    return unless permitted.key?(:proactive_alerts)

    permitted[:proactive_alerts] = @account.proactive_alert_settings.merge(permitted[:proactive_alerts].to_h)
    permitted[:proactive_alerts].permit!
  end
end
