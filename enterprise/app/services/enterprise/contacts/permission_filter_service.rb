module Enterprise::Contacts::PermissionFilterService
  def visibility
    return super unless membership&.agent? && membership.custom_role_id.present?

    permissions = membership.permissions
    return 'all' if permissions.intersect?(%w[contact_manage contact_view_all])
    return 'inbox' if permissions.include?('contact_view_inbox')

    'none'
  end

  def export?
    return super unless membership&.agent? && membership.custom_role_id.present?

    readable? && membership.permissions.intersect?(%w[contact_manage contact_export])
  end
end
