class Api::V1::Accounts::DataExportsController < Api::V1::Accounts::BaseController
  PAGE_SIZE = 25

  wrap_parameters format: []
  before_action :set_data_export, only: [:show, :download, :rerun, :retry]
  before_action :check_authorization
  around_action :handle_export_capacity

  rescue_from DataExports::InvalidOptions, with: :invalid_export
  rescue_from CustomExceptions::CustomFilter::InvalidAttribute, CustomExceptions::CustomFilter::InvalidOperator,
              CustomExceptions::CustomFilter::InvalidQueryOperator, CustomExceptions::CustomFilter::InvalidValue, with: :invalid_export

  def index
    history = policy_scope(Current.account.data_exports)
    if params.key?(:status)
      raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_status') unless params[:status] == 'active'

      history = history.active
    end
    history = history.where(id: ...before_id) if params.key?(:before_id)
    render_history(history)
  end

  def show
    render json: serialized(@data_export)
  end

  def schema
    options = DataExports::Conversations::Options.new(account: Current.account, options: { data_type: 'conversations' })
    render json: { columns: options.available_columns, default_columns: DataExports::Conversations::Rows.new(account: Current.account).headers }
  end

  def create
    options = request.request_parameters
    type = options.fetch('data_type', 'contacts')
    options = options.except('data_type') if type == 'contacts'
    render json: serialized(creation_service(options, type).perform), status: :accepted
  end

  def preview
    options = DataExports::Conversations::Options.new(account: Current.account, options: request.request_parameters).validate!
    selection = DataExports::Conversations::Selection.new(account: Current.account, user: Current.user, filters: options.filters,
                                                          payload: options.payload, list_filters: options.list_filters)
    records = selection.scope.limit(5).to_a
    rows = DataExports::Conversations::Rows.new(account: Current.account, columns: options.columns, user: Current.user).for_batch(records)
    render json: { columns: options.columns, file_format: options.include_message_history? ? 'zip' : options.format, rows: rows }
  end

  def retry
    entry = DataExports::Admission.new(Current.account).retry!(@data_export)
    render json: serialized(DataExports::CreationService.enqueue(entry)), status: :accepted
  rescue DataExports::Admission::RetryUnavailable
    render json: { code: 'export_retry_unavailable' }, status: :conflict
  end

  def rerun
    options = @data_export.export_options.except('schema_version', 'required_features', *DataExports::ContactSelection::VISIBILITY_OPTION_KEYS)
    options = options.merge('data_type' => 'conversations') if @data_export.data_type == 'conversations'
    entry = creation_service(options, @data_export.data_type).perform(replacing: @data_export)
    render json: serialized(entry), status: :accepted
  end

  def download
    render json: { download_url: DataExports::DownloadUrl.call(@data_export, host: request.base_url) }
  end

  private

  def before_id
    value = params[:before_id]
    return value.to_i if value.is_a?(String) && value.match?(/\A[1-9]\d*\z/)

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_cursor')
  end

  def set_data_export
    @data_export = Current.account.data_exports.find(params[:id])
  end

  def check_authorization
    return authorize(DataExport, :conversations?) if action_name == 'schema'
    return authorize(DataExport, :conversations?) if action_name == 'create' && request.request_parameters['data_type'] == 'conversations'

    authorize(@data_export || DataExport)
  end

  def creation_service(options, type)
    DataExports::CreationService.new(account: Current.account, initiated_by: Current.user, options: options, type: type)
  end

  def serialized(export)
    DataExportSerializer.new(export, { user: Current.user, account: Current.account, account_user: Current.account_user }).as_json
  end

  def render_history(history, code: nil, status: :ok)
    page = history.order(id: :desc).preload(:initiated_by, export_file_attachment: :blob).limit(PAGE_SIZE + 1).to_a
    render json: { payload: page.first(PAGE_SIZE).map { |entry| serialized(entry) }, has_more: page.size > PAGE_SIZE,
                   capacity: DataExports::Admission.new(Current.account).capacity, code: code }, status: status
  end

  def handle_export_capacity
    yield
  rescue DataExports::Admission::CapacityExceeded
    render_history(policy_scope(Current.account.data_exports).active, code: 'export_limit_reached', status: :conflict)
  end

  def invalid_export(error)
    render json: { message: error.message }, status: :unprocessable_entity
  end
end
