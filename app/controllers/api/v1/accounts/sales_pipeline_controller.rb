class Api::V1::Accounts::SalesPipelineController < Api::V1::Accounts::BaseController
  include SalesPipelineFeatureEnabled

  before_action :validate_settings, only: :update
  before_action :validate_activation, only: :activate

  SETTING_KEYS = %w[appointment_stage_id reentry_days auto_create_inbox_ids].freeze

  def show
    render json: settings_payload
  end

  def activate
    render json: Pipelines::ActivateService.new(account: Current.account,
                                                auto_create_inbox_ids: params[:auto_create_inbox_ids]).perform
  end

  def update
    attributes = params.expect(settings: [:appointment_stage_id, :reentry_days, { auto_create_inbox_ids: [] }])
    Current.account.with_lock do
      apply_settings(attributes)
      Current.account.save!
    end
    render json: settings_payload
  rescue ArgumentError, TypeError
    render_invalid_settings
  end

  private

  def validate_settings
    valid = params[:settings].is_a?(ActionController::Parameters) && valid_setting_keys? &&
            valid_auto_create_inbox_ids? && valid_reentry_days? && valid_appointment_stage_id?
    render_invalid_settings unless valid
  end

  def valid_setting_keys?
    (params[:settings].keys - SETTING_KEYS).empty?
  end

  def valid_auto_create_inbox_ids?
    return true unless params[:settings].key?(:auto_create_inbox_ids)

    ids = params[:settings][:auto_create_inbox_ids]
    ids.is_a?(Array) && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq.size == ids.size
  end

  def valid_reentry_days?
    return true unless params[:settings].key?(:reentry_days)

    days = params[:settings][:reentry_days]
    days.is_a?(Integer) && days.between?(1, 90)
  end

  def valid_appointment_stage_id?
    return true unless params[:settings].key?(:appointment_stage_id)

    id = params[:settings][:appointment_stage_id]
    id.nil? || (id.is_a?(Integer) && id.positive?)
  end

  def validate_activation
    return unless params.key?(:auto_create_inbox_ids)

    ids = params[:auto_create_inbox_ids]
    render_invalid_activation unless valid_activation_inboxes?(ids)
  end

  def valid_activation_inboxes?(ids)
    ids.is_a?(Array) && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq.size == ids.size &&
      Inbox.where(account_id: Current.account.id, id: ids).count == ids.size
  end

  def render_invalid_activation
    render json: { error: 'Invalid auto_create_inbox_ids' }, status: :unprocessable_entity
  end

  def apply_settings(attributes)
    apply_inbox_settings(attributes)
    apply_appointment_stage(attributes)
    apply_reentry_days(attributes)
  end

  def apply_inbox_settings(attributes)
    return unless attributes.key?(:auto_create_inbox_ids)

    ids = attributes[:auto_create_inbox_ids]
    raise ArgumentError unless Inbox.where(account_id: Current.account.id, id: ids).count == ids.size

    Current.account.pipeline_auto_create_inbox_ids = ids
  end

  def apply_appointment_stage(attributes)
    return unless attributes.key?(:appointment_stage_id)

    id = attributes[:appointment_stage_id]
    raise ArgumentError if id && !Current.account.pipeline_stages.exists?(id: id, kind: 'open')

    Current.account.pipeline_appointment_stage_id = id
  end

  def apply_reentry_days(attributes)
    return unless attributes.key?(:reentry_days)

    Current.account.pipeline_reentry_days = attributes[:reentry_days]
  end

  def settings_payload
    SalesPipelineSerializer.new(Current.account).as_json(activated: Current.account.pipeline_stages.exists?, opportunities: visible_opportunities)
  end

  def render_invalid_settings
    render json: { error: 'Invalid settings' }, status: :unprocessable_entity
  end
end
