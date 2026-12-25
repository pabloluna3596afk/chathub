# Administrators only: how much ChatHub has learned about this account's labels (the "Experimental" section).
class Api::V1::Accounts::Captain::LabelSuggestionsController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def show
    render json: LabelLearning::Panel.new(Current.account).call
  end

  private

  def check_admin_authorization?
    return if Current.account_user&.administrator?

    render json: { error: I18n.t('errors.access_denied') }, status: :forbidden
  end
end
