module Enterprise::ContactPolicy
  def merge?
    return @account_user.permissions.include?('contact_manage') if @account_user.custom_role_id.present?

    super
  end

  def export?
    @account_user.custom_role&.permissions&.include?('contact_manage') || super
  end

  def import?
    @account_user.custom_role&.permissions&.include?('contact_manage') || super
  end
end
