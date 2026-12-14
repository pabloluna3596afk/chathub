class Api::V1::Accounts::SavedReportPanelsController < Api::V1::Accounts::BaseController
  DETAIL_TABLE_KINDS = %w[conversations contacts].freeze
  PANEL_FIELDS = %w[schema_version timezone name description date_preset custom_since custom_until date_attribute filters widgets business_hours
                    favorite].freeze
  METADATA_FIELDS = %i[name description favorite].freeze

  rescue_from CustomExceptions::InvalidReportDateRange do |exception|
    render_could_not_create_error(exception.message)
  end

  rescue_from CustomExceptions::InvalidPanelDefinition do |exception|
    render json: { code: 'invalid_panel_definition', errors: exception.errors }, status: :unprocessable_entity
  end

  before_action :check_authorization
  before_action :fetch_panel, only: [:show, :update, :destroy, :run, :export, :conversion_preview]
  before_action :validate_versioned_definition, only: [:create, :update, :preview]
  before_action :validate_widget_configuration, only: [:create, :update, :preview]
  before_action :ensure_report_download_enabled, only: [:export]
  before_action :ensure_customer_data_download_enabled, only: [:export], if: :detail_tables?

  def index
    @panels = Current.account.saved_report_panels.ordered
  end

  def show; end

  def capabilities
    render json: Reports::PanelCapabilities.new(account: Current.account).perform
  end

  def create
    @panel = Current.account.saved_report_panels.create!(
      panel_params.merge(created_by: Current.user)
    )
  end

  def update
    @panel.with_lock do
      if @panel.schema_version == 2 || @versioned_definition
        expected = params[:expected_lock_version]
        next render json: { code: 'panel_update_conflict' }, status: :conflict unless expected.is_a?(Integer) && expected == @panel.lock_version
      end
      @panel.legacy_definition = @panel.panel_definition.deep_dup if @panel.schema_version == 1 && @versioned_definition
      @panel.update!(panel_params)
    end
  end

  def destroy
    @panel.destroy!
    head :no_content
  end

  def run
    runner = build_runner
    result = @panel.schema_version == 2 ? runner.perform(widget_id: params[:widget_id]) : runner.perform
    render json: result
  end

  def conversion_preview
    return render json: { code: 'panel_already_converted' }, status: :unprocessable_entity unless @panel.schema_version == 1

    render json: Reports::PanelConversionService.new(panel: @panel, user: Current.user).perform
  end

  def preview
    @panel = SavedReportPanel.new(panel_params.merge(account: Current.account, created_by: Current.user))
    if @versioned_definition
      return render json: Reports::PanelExecutionService.new(definition: @versioned_definition, panel: @panel, account: Current.account,
                                                             user: Current.user, overrides: panel_overrides).perform
    end

    render json: build_runner.perform
  end

  def export
    result = build_runner.perform

    exporter = @panel.schema_version == 2 ? Reports::PanelContextExportService : Reports::PanelExportService
    xlsx_data = exporter.new(result).to_xlsx
    send_data xlsx_data,
              filename: ExportFilename.build(
                account: Current.account,
                resource: "panel-#{@panel.id}",
                extension: 'xlsx'
              ),
              type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  end

  private

  def panel_overrides
    return {} unless params.key?(:overrides)

    raw = params[:overrides]
    raise CustomExceptions::InvalidPanelDefinition, [{ path: 'overrides', code: 'invalid_shape' }] unless raw.is_a?(ActionController::Parameters)

    raw.to_unsafe_h
  end

  def validate_versioned_definition
    raw = params[:saved_report_panel]
    raise CustomExceptions::InvalidPanelDefinition, [{ path: 'definition', code: 'invalid_shape' }] unless raw.is_a?(ActionController::Parameters)

    return unless raw.key?(:schema_version) || @panel&.schema_version == 2

    definition = @panel ? @panel.panel_definition : {}
    definition.merge!(raw.to_unsafe_h)
    validator = Reports::PanelDefinitionValidator.new(definition: definition, account: Current.account, user: Current.user)
    validator.validate!(preview: action_name == 'preview', creating: action_name == 'create')
    @versioned_definition = definition
  end

  def validate_widget_configuration
    return if @versioned_definition
    return if action_name == 'update' && (panel_params.keys - METADATA_FIELDS).empty?

    candidate = @panel ? @panel.dup : SavedReportPanel.new(account: Current.account, created_by: Current.user)
    candidate.assign_attributes(panel_params)
    candidate.validate_configuration!
  end

  def build_runner
    if @panel.schema_version == 2
      return Reports::PanelExecutionService.new(definition: @panel.panel_definition, panel: @panel, account: Current.account,
                                                user: Current.user, overrides: panel_overrides)
    end

    Reports::PanelRunnerService.new(
      panel: @panel,
      account: Current.account,
      user: Current.user,
      timezone_offset: params[:timezone_offset],
      date_overrides: params.slice(:since, :until).to_unsafe_h.symbolize_keys
    )
  end

  def check_authorization
    raise Pundit::NotAuthorizedError unless Current.account_user.administrator?

    authorize :report, :view?
  rescue Pundit::NotAuthorizedError
    render json: { error: I18n.t('errors.account.not_authorized') }, status: :forbidden
  end

  # A panel with a table of conversations or contacts carries personal data (names, phones, emails, documents): its
  # export needs the customer-data download switch too, not only the one of aggregate reports.
  def detail_tables?
    Array(@panel.widgets).any? { |widget| DETAIL_TABLE_KINDS.include?(widget.with_indifferent_access[:table_kind].to_s) }
  end

  def fetch_panel
    @panel = Current.account.saved_report_panels.find(params[:id])
  end

  def panel_params
    raw = params.require(:saved_report_panel)
    raw.slice(*PANEL_FIELDS).to_unsafe_h.to_h { |key, value| [key.to_sym, cast_panel_value(key, value)] }
  end

  def cast_panel_value(key, value)
    return value if @versioned_definition

    case key
    when 'custom_since', 'custom_until' then cast_unix(value)
    when 'date_attribute' then value.to_s
    when 'business_hours', 'favorite' then ActiveModel::Type::Boolean.new.cast(value)
    else value
    end
  end

  def cast_unix(value)
    return nil if value.blank?

    value.to_i
  end
end
