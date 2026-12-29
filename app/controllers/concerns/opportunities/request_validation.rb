module Opportunities::RequestValidation
  extend ActiveSupport::Concern

  PARAMETER_TYPES = { contact_id: Integer, conversation_display_id: Integer, pipeline_stage_id: Integer, assignee_id: Integer,
                      lost_reason_id: Integer, amount: Numeric, lost_note: String, reason: String }.freeze
  NULLABLE_PARAMETERS = %i[conversation_display_id assignee_id amount lost_note].freeze
  POSITIVE_ID_PARAMETERS = %i[contact_id conversation_display_id pipeline_stage_id assignee_id lost_reason_id].freeze
  LIST_FILTERS = %w[status stage_id assignee_id inbox_id source contact_id q page sort].freeze
  BOARD_FILTERS = %w[stage_id status assignee_id inbox_id source sort q].freeze
  FRAMEWORK_FILTERS = %w[account_id controller action format].freeze
  NUMERIC_FILTERS = %i[stage_id assignee_id inbox_id contact_id page].freeze

  private

  def render_record_invalid(exception)
    return super unless exception.record.errors.of_kind?(:name, :taken)

    log_handled_error(exception)
    render json: { error: 'catalog_name_taken', message: exception.record.errors.full_messages.join(', '),
                   attributes: exception.record.errors.attribute_names }, status: :unprocessable_entity
  end

  def validate_opportunity_parameters
    render_invalid_parameters unless valid_parameters?
  end

  def validate_opportunity_resource_id
    return if params[:id].is_a?(String) && params[:id].match?(/\A[1-9]\d*\z/)

    render_invalid_parameters
  end

  def valid_parameters?
    !params.key?(:conversation_id) && valid_parameter_types? && valid_action_parameters? && valid_positive_ids? &&
      valid_amount? && valid_move_reason?
  end

  def valid_parameter_types?
    PARAMETER_TYPES.all? { |key, type| !params.key?(key) || params[key].is_a?(type) || nullable_parameter?(key) }
  end

  def nullable_parameter?(key)
    NULLABLE_PARAMETERS.include?(key) && params[key].nil?
  end

  def valid_action_parameters?
    key = { 'create' => :contact_id, 'lose' => :lost_reason_id, 'move' => :pipeline_stage_id }[action_name]
    key.nil? || params[key].is_a?(Integer)
  end

  def valid_positive_ids?
    POSITIVE_ID_PARAMETERS.all? { |key| !params[key].is_a?(Integer) || params[key].positive? }
  end

  def valid_amount?
    amount = params[:amount]
    return true unless amount.is_a?(Numeric)

    amount.finite? && amount.between?(0, Opportunity::MAX_AMOUNT) && (BigDecimal(amount.to_s) * 100).frac.zero?
  end

  def valid_move_reason?
    !params.key?(:reason) || %w[manual drag].include?(params[:reason])
  end

  def render_invalid_parameters
    render json: { error: 'Invalid opportunity parameters' }, status: :unprocessable_entity
  end

  def validate_filters
    render_invalid_filters unless valid_filters?
  end

  def valid_filters?
    request.raw_post.blank? && request.request_parameters.blank? && unexpected_filter_keys.empty? && valid_filter_values?
  end

  def unexpected_filter_keys
    (params.keys.map(&:to_s) - selected_filter_keys - FRAMEWORK_FILTERS)
  end

  def selected_filter_keys
    action_name == 'board' ? BOARD_FILTERS : LIST_FILTERS
  end

  def valid_filter_values?
    numeric_filters_valid? && valid_status_filter? && valid_source_filter? && valid_query_filter? && valid_sort_filter?
  end

  def valid_sort_filter?
    !params.key?(:sort) || (params[:sort].is_a?(String) && Opportunities::Ordering::SORT_ORDERS.include?(params[:sort]))
  end

  def numeric_filters_valid?
    NUMERIC_FILTERS.all? do |key|
      next true unless params.key?(key)

      values = %i[stage_id assignee_id inbox_id].include?(key) ? Array.wrap(params[key]) : [params[key]]
      values.present? && values.all? { |value| valid_numeric_filter_value?(key, value) }
    end
  end

  def valid_numeric_filter_value?(key, value)
    pattern = key == :assignee_id ? /\A(?:0|[1-9]\d*)\z/ : /\A[1-9]\d*\z/
    value.is_a?(String) && value.match?(pattern)
  end

  def valid_status_filter?
    !params.key?(:status) || (Array.wrap(params[:status]).present? &&
      Array.wrap(params[:status]).all? { |value| Opportunity::STATUSES.include?(value) })
  end

  def valid_source_filter?
    !params.key?(:source) || (Array.wrap(params[:source]).present? &&
      Array.wrap(params[:source]).all? { |value| Opportunity::SOURCES.include?(value) })
  end

  def valid_query_filter?
    !params.key?(:q) || params[:q].is_a?(String)
  end

  def render_invalid_filters
    render json: { error: 'Invalid opportunity filters' }, status: :unprocessable_entity
  end
end
