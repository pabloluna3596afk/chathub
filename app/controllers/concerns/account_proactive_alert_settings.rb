module AccountProactiveAlertSettings
  private

  def validate_proactive_alerts_setting
    return unless params.key?(:proactive_alerts)

    render json: { error: I18n.t('errors.inbox.proactive_alerts.per_inbox') }, status: :unprocessable_entity
  end
end
