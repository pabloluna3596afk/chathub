module Enterprise::ContactPolicy
  def import?
    @account_user.custom_role&.permissions&.include?('contact_manage') || super
  end
end
