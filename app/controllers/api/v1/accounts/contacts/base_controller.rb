class Api::V1::Accounts::Contacts::BaseController < Api::V1::Accounts::BaseController
  before_action :ensure_contact

  private

  def ensure_contact
    @contact = visible_contacts.find(params[:contact_id])
    authorize @contact, request.get? ? :show? : :update?
  end
end
