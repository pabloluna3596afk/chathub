module Enterprise::Contacts::DuplicateCandidatesService
  private

  def include_unlinked_contacts?
    membership = user_context[:account_user]
    membership&.custom_role_id.blank? || membership.permissions.include?('contact_manage')
  end
end
