class Api::V1::Accounts::Actions::ContactMergesController < Api::V1::Accounts::BaseController
  before_action :set_base_contact, only: [:create]
  before_action :set_mergee_contact, only: [:create]
  before_action :authorize_merge, only: [:create]

  def create
    contact_merge_action = ContactMergeAction.new(
      account: Current.account,
      base_contact: @base_contact,
      mergee_contact: @mergee_contact
    )
    contact_merge_action.perform
  end

  private

  def authorize_merge
    service = Contacts::DuplicateCandidatesService.new(account: Current.account, user: Current.user, contact: @base_contact)
    [@base_contact, @mergee_contact].each do |contact|
      authorize contact, :merge?
      service.visible_contacts.find(contact.id)
      raise Pundit::NotAuthorizedError unless service.mergeable?(contact)
    end
  end

  def set_base_contact
    @base_contact = contacts.find(params[:base_contact_id])
  end

  def set_mergee_contact
    @mergee_contact = contacts.find(params[:mergee_contact_id])
  end

  def contacts
    @contacts ||= Current.account.contacts
  end
end
