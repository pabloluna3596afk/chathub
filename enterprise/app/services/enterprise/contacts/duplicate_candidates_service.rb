module Enterprise::Contacts::DuplicateCandidatesService
  private

  def include_unlinked_contacts?
    membership = account.account_users.find_by!(user_id: user.id)
    membership.custom_role_id.blank? || membership.permissions.include?('contact_manage')
  end
end
