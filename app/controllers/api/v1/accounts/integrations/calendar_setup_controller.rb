class Api::V1::Accounts::Integrations::CalendarSetupController < Api::V1::Accounts::Integrations::CalendarConfigurationController
  before_action :check_admin_authorization?

  PRESETS = {
    'clinic' => [['consultation', 30], ['treatment', 60], ['checkup', 15]],
    'salon' => [['haircut', 30], ['styling', 60]],
    'sales' => [['discovery', 30], ['demo', 45]],
    'spaces' => [['court', 60]],
    'blank' => []
  }.freeze

  def index
    render json: Current.account.settings.fetch('calendar_setup', {})
  end

  def create
    business = params[:business_type]
    raise ArgumentError unless business.is_a?(String) && PRESETS.key?(business)

    Current.account.with_lock do
      unless Current.account.settings['calendar_setup']
        PRESETS.fetch(business).each do |key, duration|
          Current.account.calendar_services.create!(name: I18n.t("calendar_setup.services.#{key}", locale: Current.account.locale),
                                                    duration_minutes: duration)
        end
        Current.account.update!(settings: Current.account.settings.merge('calendar_setup' => { 'business_type' => business }))
      end
    end
    index
  end

  def complete
    Current.account.with_lock do
      raise ArgumentError unless Current.account.settings.key?('calendar_setup')

      setup = Current.account.settings.fetch('calendar_setup')
      Current.account.update!(settings: Current.account.settings.merge('calendar_setup' => setup.merge('completed' => true)))
    end
    index
  end
end
