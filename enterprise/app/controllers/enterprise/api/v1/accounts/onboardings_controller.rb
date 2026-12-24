module Enterprise::Api::V1::Accounts::OnboardingsController
  def show_assistant
    @account = Current.account
    return render_assistant_draft unless onboarding_assistant_available?

    assistant_id = @account.custom_attributes['onboarding_assistant_id']
    @assistant = @account.captain_assistants.find_by(id: assistant_id) if assistant_id.present?
    render_assistant_draft
  end

  def create_assistant
    @account = Current.account
    return render_could_not_create_error(I18n.t('onboarding.assistant.invalid')) unless valid_assistant_draft_params?

    attributes = assistant_draft_params.to_h.symbolize_keys
    selections = attributes.extract!(:tasks, :details)
    @assistant = Onboarding::CaptainDraftService.new(account: @account, **attributes, selections: selections).perform
    render_assistant_draft
  rescue Captain::Assistant::LimitExceededError
    limit = @account.plan_limit(:max_captain_assistants)
    render json: { error: I18n.t('captain.assistant.limit_exceeded', locale: @account.locale, limit: limit),
                   error_code: 'assistant_limit', limit: limit }, status: :unprocessable_entity
  rescue Onboarding::CaptainDraftService::Unavailable
    render_could_not_create_error(I18n.t('onboarding.assistant.unavailable'))
  end

  def help_center_generation
    @account = Current.account
    render json: help_center_generation_status
  end

  private

  def onboarding_assistant_available?
    @account.feature_enabled?('captain_integration') && @account.feature_enabled?('captain_integration_v2')
  end

  def complete_account_details
    previous_name = @account.name
    super
    return unless @account.saved_change_to_name?

    assistant_id = @account.custom_attributes['onboarding_assistant_id']
    return if assistant_id.blank?

    assistant = @account.captain_assistants.find_by(id: assistant_id)
    return if assistant.blank?

    assistant.with_lock do
      next unless assistant.name == "#{Captain::Assistant::DEFAULT_NAME_PREFIX}#{previous_name}"

      assistant.update!(name: "#{Captain::Assistant::DEFAULT_NAME_PREFIX}#{@account.name}",
                        config: assistant.config.merge('product_name' => @account.name))
    end
  end

  def assistant_draft_params
    params.permit(:name, :goal, :tone, :details, tasks: [])
  end

  def valid_assistant_draft_params?
    values = assistant_draft_params
    valid_assistant_text?(values[:name], Captain::Assistant::NAME_LENGTH_LIMIT) && valid_assistant_text?(values[:goal], 2000) &&
      Onboarding::CaptainDraftTemplates::TONES.key?(values[:tone]) && valid_assistant_tasks?
  end

  def valid_assistant_text?(value, limit)
    value.is_a?(String) && value.strip.present? && value.length <= limit
  end

  def valid_assistant_tasks?
    return false if params.key?(:details) && (!params[:details].is_a?(String) || params[:details].length > 2000)
    return true unless params.key?(:tasks)

    params[:tasks].is_a?(Array) && params[:tasks].uniq == params[:tasks] &&
      (params[:tasks] - %w[questions requests information handoff]).empty?
  end

  def render_assistant_draft
    @assistant_available = onboarding_assistant_available?
    render 'api/v1/accounts/onboardings/assistant'
  end

  def create_onboarding_inboxes
    super
    create_help_center
  end

  def complete_inbox_setup
    return unless current_step == ::Api::V1::Accounts::OnboardingsController::STEP_INBOX_SETUP

    # Drop the onboarding-only generation pointer; the OSS method's save! persists both deletions.
    @account.custom_attributes.delete('help_center_generation_id')
    super
  end

  def create_help_center
    return if custom_attributes_params[:website].blank?

    Onboarding::HelpCenterCreationService.new(@account, Current.user).perform
  end

  def help_center_generation_status
    generation_id = help_center_generation_id
    return super if generation_id.blank?

    state = Onboarding::HelpCenterGenerationState.current(generation_id)

    {
      generation_id: generation_id,
      state: state,
      articles_count: articles_count,
      categories_count: categories_count
    }
  end

  def help_center_generation_id
    @account.custom_attributes['help_center_generation_id']
  end

  def articles_count
    onboarding_portal&.articles&.count || 0
  end

  def categories_count
    onboarding_portal&.categories&.count || 0
  end

  def onboarding_portal
    @onboarding_portal ||= @account.portals.first
  end
end
