module ContactVisibility
  private

  def validate_contact_permissions_settings
    valid_visibility = !params.key?(:agent_contact_visibility) || %w[all inbox].include?(params[:agent_contact_visibility])
    valid_export = !params.key?(:agent_contact_export) || [true, false].include?(params[:agent_contact_export])
    render_could_not_create_error('Invalid contact permissions') unless valid_visibility && valid_export
  end

  def visible_contacts
    Contacts::PermissionFilterService.new(Current.account.contacts, Current.user, Current.account).perform
  end
end
