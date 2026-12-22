class Api::V1::Accounts::Contacts::DuplicatesController < Api::V1::Accounts::BaseController
  def index
    contact = Current.account.contacts.find(params[:contact_id])
    authorize contact, :show?
    service = Contacts::DuplicateCandidatesService.new(account: Current.account, user: Current.user, contact: contact)
    service.visible_contacts.find(contact.id)
    can_merge = mergeable?(contact, service)
    candidates = service.perform.select { |candidate| policy(candidate).show? }

    render json: { payload: candidates.map do |candidate|
      candidate.slice(:id, :name, :email, :phone_number, :document_number).merge(
        can_merge: can_merge && mergeable?(candidate, service)
      )
    end }
  end

  private

  def mergeable?(contact, service)
    policy(contact).merge? && service.mergeable?(contact)
  end
end
