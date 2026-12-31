module InternalTaskParameters
  extend ActiveSupport::Concern

  included do
    rescue_from CustomExceptions::InternalTask do |error|
      render json: error.to_hash, status: error.http_status
    end
  end

  private

  def task_attributes
    attributes = params.expect(internal_task: [
                                 :task_template_id, :title, :description, :assigned_to_id, :team_id, :priority,
                                 :due_at, :depends_on_task_id, :source_message_id, :status, :blocked_reason, :request_id, { metadata: {} }
                               ]).to_h.symbolize_keys
    validate_due_date(attributes[:due_at]) if attributes[:due_at].present?
    request_id = attributes[:request_id]
    if request_id.present? && !(request_id.is_a?(String) && request_id.match?(/\A[0-9a-f-]{36}\z/i))
      raise CustomExceptions::InternalTask.new(reason: :invalid_request)
    end

    attributes
  end

  def validate_due_date(value)
    valid = value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:\d{2})\z/)
    raise CustomExceptions::InternalTask.new(reason: :invalid_date) unless valid

    begin
      Time.iso8601(value)
    rescue ArgumentError
      raise CustomExceptions::InternalTask.new(reason: :invalid_date)
    end
  end

  def validate_query
    valid = { status: InternalTask::STATUSES, priority: InternalTask::PRIORITIES }.all? do |key, allowed|
      value = params[key]
      value.blank? || (value.is_a?(String) && (value.split(',') - allowed).empty?)
    end
    valid = [valid, params[:page].blank? || params[:page].to_s.match?(/\A[1-9]\d*\z/), valid_sort?, valid_identity_filters?].all?
    raise CustomExceptions::InternalTask.new(reason: :invalid_request) unless valid
  end

  def valid_sort?
    { sort: InternalTasks::Query::SORT_COLUMNS.keys, order: ['', '-'] }.all? do |key, allowed|
      params[key].nil? || allowed.include?(params[key])
    end
  end

  def valid_identity_filters?
    { team_id: /\A[1-9]\d*(?:,[1-9]\d*)*\z/, contact_id: /\A[1-9]\d*\z/ }.all? do |key, pattern|
      value = params[key]
      value.nil? || (value.is_a?(String) && value.match?(pattern))
    end
  end

  def validate_bulk
    ids = params[:ids]
    valid_ids = ids.is_a?(Array) && ids.size.between?(1, 100) && ids.all? { |id| id.is_a?(Integer) && id.positive? }
    raise CustomExceptions::InternalTask.new(reason: :invalid_request) unless valid_ids && %w[assign complete].include?(params[:operation])
  end
end
