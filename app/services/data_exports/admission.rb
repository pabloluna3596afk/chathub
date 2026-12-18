class DataExports::Admission
  LIMIT = 2

  class CapacityExceeded < StandardError; end
  class RetryUnavailable < StandardError; end

  def initialize(account)
    @account = account
  end

  def create!(requester:, type:, options:, replacing: nil)
    @account.with_lock do
      replace_stalled!(replacing) if replacing
      check_capacity!
      exports.create!(initiated_by: requester, data_type: type,
                      name: I18n.t("data_exports.names.#{type}", date: Date.current.iso8601),
                      export_options: options, active_run_id: SecureRandom.uuid)
    end
  end

  def retry!(entry)
    @account.with_lock do
      export = exports.lock.find(entry.id)
      raise RetryUnavailable unless export.retryable?
      raise Pundit::NotAuthorizedError unless export.requester_authorized?

      check_capacity!(export)
      export.update!(status: :pending, active_run_id: SecureRandom.uuid, started_at: nil, completed_at: nil, processed_records: 0,
                     total_records: nil, error_message: nil, notification_sent_at: nil)
      export
    end
  end

  def capacity
    { limit: LIMIT, in_use: exports.active.count }
  end

  private

  def exports
    DataExport.where(account_id: @account.id)
  end

  def replace_stalled!(previous)
    entry = exports.lock.find(previous.id)
    return unless entry.pending? || entry.processing?

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.still_running') unless entry.stalled?

    entry.update!(status: :failed, completed_at: Time.current, active_run_id: nil, error_message: I18n.t('data_exports.errors.replaced'))
  end

  def check_capacity!(entry = nil)
    active = exports.active
    active = active.where.not(id: entry.id) if entry
    raise CapacityExceeded if active.limit(LIMIT).count >= LIMIT
  end
end
