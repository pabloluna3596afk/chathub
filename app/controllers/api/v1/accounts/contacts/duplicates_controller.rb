class Api::V1::Accounts::Contacts::DuplicatesController < Api::V1::Accounts::BaseController
  def index
    contact = Current.account.contacts.find(params[:contact_id])
    authorize contact, :show?
    service = Contacts::DuplicateCandidatesService.new(account: Current.account, user: Current.user, contact: contact)
    service.visible_contacts.find(contact.id)
    candidates = service.perform
    mergeable_ids = mergeable_candidate_ids(service, contact, candidates)

    render json: { payload: candidates.map do |candidate|
      candidate.slice(:id, :name, :email, :phone_number, :document_number).merge(
        can_merge: mergeable_ids.include?(candidate.id)
      )
    end }
  end

  private

  def mergeable_candidate_ids(service, contact, candidates)
    return Set.new unless policy(contact).merge? && service.mergeable?(contact)

    service.mergeable_contacts.where(id: candidates.select(:id)).pluck(:id).to_set
  end
end
