class Api::V1::Accounts::SettingsPresetsController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?
  before_action :validate_area
  before_action :validate_preset_ids, only: :create

  rescue_from Presets::SettingsActivationService::Unavailable do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def index
    render json: { items: activation_service.catalog }
  end

  def create
    render json: { resources: activation_service.activate(params[:preset_ids]) }
  end

  private

  def validate_area
    return if Presets::SettingsCatalog::AREAS.include?(params[:area])

    render json: { error: I18n.t('settings_presets.invalid') }, status: :unprocessable_entity
  end

  def validate_preset_ids
    ids = params[:preset_ids]
    allowed = Presets::SettingsCatalog.items(params[:area]).pluck(:id)
    return if ids.is_a?(Array) && ids.any? && ids.length <= allowed.length && ids.all? { |id| id.is_a?(String) && allowed.include?(id) }

    render json: { error: I18n.t('settings_presets.invalid') }, status: :unprocessable_entity
  end

  def activation_service
    Presets::SettingsActivationService.new(account: Current.account, user: current_user, area: params[:area])
  end
end
