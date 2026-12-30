# Agents who can see the sales of a conversation: the same ones Opportunities::PermissionFilterService lets in.
class Opportunities::AudienceService
  pattr_initialize [:account!, :conversation, :inbox_id]

  def self.for_opportunity(opportunity)
    new(account: opportunity.account, conversation: opportunity.conversation, inbox_id: opportunity.inbox_id)
  end

  def self.everyone_tokens(account)
    account.users.pluck(:pubsub_token).compact.uniq
  end

  def agents
    return account.agents.to_a if conversation.nil? && inbox_id.nil?

    members.select { |member| visible_to?(member) }.map(&:user)
  end

  def tokens
    (agents.map(&:pubsub_token) + account.administrators.pluck(:pubsub_token)).compact.uniq
  end

  private

  def members
    associations = [:user]
    associations << :custom_role if AccountUser.reflect_on_association(:custom_role)
    account.account_users.agent.where(user_id: candidate_ids).includes(*associations)
  end

  def candidate_ids
    ids = InboxMember.where(inbox_id: conversation&.inbox_id || inbox_id).pluck(:user_id)
    ids += TeamMember.where(team_id: conversation.team_id).pluck(:user_id) if conversation&.team_id
    ids
  end

  def visible_to?(member)
    return Opportunities::PermissionFilterService::WHOLE_INBOX_PERMISSIONS.intersect?(member.permissions) unless conversation

    context = { user: member.user, account: account, account_user: member }
    Opportunities::AudiencePolicy.new(context, conversation, participant_ids: participant_ids).show?
  end

  def participant_ids
    @participant_ids ||= conversation.conversation_participants.pluck(:user_id)
  end
end
