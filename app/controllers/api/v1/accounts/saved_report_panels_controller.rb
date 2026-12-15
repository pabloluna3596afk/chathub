class Api::V1::Accounts::SavedReportPanelsController < Api::V1::Accounts::BaseController
  PANEL_FIELDS = Reports::PanelDefinitionValidator::KEYS

  rescue_from CustomExceptions::InvalidPanelDefinition do |exception|
    render json: { code: 'invalid_panel_definition', errors: exception.errors }, status: :unprocessable_entity
  end

  before_action :check_authorization
  before_action :fetch_panel, only: [:show, :update, :destroy, :run]
  before_action :validate_definition, only: [:create, :update, :preview]

  def index
    @panels = Current.account.saved_report_panels.ordered
  end

  def show; end

  def capabilities
    render json: Reports::PanelCapabilities.new(account: Current.account).perform
  end

  def create
    @panel = Current.account.saved_report_panels.create!(panel_params.merge(created_by: Current.user))
  end

  def update
    @panel.with_lock do
      expected = params[:expected_lock_version]
      next render json: { code: 'panel_update_conflict' }, status: :conflict unless expected.is_a?(Integer) && expected == @panel.lock_version

      @panel.update!(panel_params)
    end
  end

  def destroy
    @panel.destroy!
    head :no_content
  end

  def run
    render json: runner(@panel).perform(widget_id: params[:widget_id])
  end

  def preview
    panel = SavedReportPanel.new(panel_params.merge(account: Current.account, created_by: Current.user))
    render json: runner(panel).perform
  end

  private

  def panel_overrides
    return {} unless params.key?(:overrides)

    raw = params[:overrides]
    raise CustomExceptions::InvalidPanelDefinition, [{ path: 'overrides', code: 'invalid_shape' }] unless raw.is_a?(ActionController::Parameters)

    raw.to_unsafe_h
  end

  def validate_definition
    raw = params[:saved_report_panel]
    raise CustomExceptions::InvalidPanelDefinition, [{ path: 'definition', code: 'invalid_shape' }] unless raw.is_a?(ActionController::Parameters)

    definition = (@panel ? @panel.panel_definition : {}).merge(raw.to_unsafe_h)
    Reports::PanelDefinitionValidator.new(definition: definition, account: Current.account, user: Current.user)
                                     .validate!(preview: action_name == 'preview', creating: action_name == 'create')
  end

  def runner(panel)
    Reports::PanelExecutionService.new(definition: panel.panel_definition, panel: panel, account: Current.account,
                                       user: Current.user, overrides: panel_overrides)
  end

  def check_authorization
    raise Pundit::NotAuthorizedError unless Current.account_user.administrator?

    authorize :report, :view?
  rescue Pundit::NotAuthorizedError
    render json: { error: I18n.t('errors.account.not_authorized') }, status: :forbidden
  end

  def fetch_panel
    @panel = Current.account.saved_report_panels.find(params[:id])
  end

  def panel_params
    params.require(:saved_report_panel).slice(*PANEL_FIELDS).to_unsafe_h.symbolize_keys
  end
end
