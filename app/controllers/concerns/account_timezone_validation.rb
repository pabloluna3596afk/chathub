module AccountTimezoneValidation
  private

  def validate_account_timezone
    return unless params.key?(:timezone)

    zone = params[:timezone]
    return if zone.is_a?(String) && ActiveSupport::TimeZone[zone].present?

    render_could_not_create_error(I18n.t('errors.account.reporting_timezone.invalid'))
  end
end
