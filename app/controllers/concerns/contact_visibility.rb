module ContactVisibility
  private

  def visible_contacts
    Contacts::PermissionFilterService.new(Current.account.contacts, Current.user, Current.account).perform
  end
end
