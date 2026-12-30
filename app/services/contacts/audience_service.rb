class Contacts::AudienceService
  def self.tokens(contact)
    account = contact.account
    return [] unless account

    memberships = account.account_users.includes(:user)
    memberships = memberships.includes(:custom_role) if AccountUser.reflect_on_association(:custom_role)
    recipients = memberships.reduce(User.none) do |scope, membership|
      access = Contacts::PermissionFilterService.new(account.contacts, membership.user, account, membership: membership)
      visible = access.perform.where(id: contact.id).select('1').arel.exists
      scope.or(User.where(id: membership.user_id).where(visible))
    end
    recipients.pluck(:pubsub_token)
  end
end
