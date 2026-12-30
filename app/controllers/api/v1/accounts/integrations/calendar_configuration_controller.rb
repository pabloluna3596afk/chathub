class Api::V1::Accounts::Integrations::CalendarConfigurationController < Api::V1::Accounts::Integrations::BaseController
  before_action :check_admin_authorization?, unless: -> { action_name == 'index' }
  wrap_parameters format: []

  rescue_from ActiveRecord::RecordInvalid, ArgumentError, RangeError, Whatsapp::TemplateComponentsBuilder::Invalid do
    render json: { error: 'invalid_input' }, status: :unprocessable_entity
  end

  private

  def record_id
    value = params[:id]
    raise Whatsapp::TemplateComponentsBuilder::Invalid, 'invalid_input' unless value.is_a?(String) && value.match?(/\A[1-9]\d*\z/)

    value
  end

  def typed_params(types)
    types.each do |key, type|
      next unless params.key?(key)

      raise Whatsapp::TemplateComponentsBuilder::Invalid, 'invalid_input' unless valid_type?(params[key], type)
    end
    params.permit(*types.keys).to_h
  end

  def valid_type?(value, type)
    case type
    when :boolean then [true, false].include?(value)
    when :id then value.is_a?(Integer) && value.positive?
    when :optional_id then value.nil? || valid_type?(value, :id)
    else value.is_a?(type)
    end
  end

  def resource_payload(record)
    data = record.attributes.except('created_at', 'updated_at')
    return data unless Current.account_user.administrator?

    data.merge('future_appointments_count' => record.future_appointments.count)
  end
end
