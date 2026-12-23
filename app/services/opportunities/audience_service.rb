# Agents who receive the realtime events of a sale: the same ones Opportunities::PermissionFilterService lets see it.
# Administrators are added by the listener.
class Opportunities::AudienceService
  pattr_initialize :opportunity

  def perform
    return account.agents if conversation.nil? && opportunity.inbox_id.nil?

    members.select { |member| visible_to?(member) }.map(&:user)
  end

  private

  delegate :account, :conversation, to: :opportunity

  def members
    associations = [:user]
    associations << :custom_role if AccountUser.reflect_on_association(:custom_role)
    inbox_members = InboxMember.where(inbox_id: conversation&.inbox_id || opportunity.inbox_id)
    account.account_users.agent.where(user_id: inbox_members.select(:user_id)).includes(*associations)
  end

  def visible_to?(member)
    return true if Opportunities::PermissionFilterService::WHOLE_INBOX_PERMISSIONS.intersect?(member.permissions)
    return false unless conversation

    ConversationPolicy.new({ user: member.user, account: account, account_user: member }, conversation).show?
  end
end
