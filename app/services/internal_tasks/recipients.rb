class InternalTasks::Recipients
  def self.eligible(conversation, inbox_only: false)
    candidates = conversation.inbox.assignable_agents
    candidates |= conversation.team.members.to_a if !inbox_only && conversation.team
    memberships = conversation.account.account_users.includes(:custom_role).where(user_id: candidates.map(&:id)).index_by(&:user_id)

    candidates.select do |user|
      membership = memberships[user.id]
      next false unless membership
      next true unless membership.custom_role_id

      ConversationPolicy.new({ user: user, account: conversation.account, account_user: membership }, conversation).show?
    end
  end

  def self.for_task(task, assigned_to_id: task.assigned_to_id, team_id: task.team_id)
    users = eligible(task.conversation)
    return users if assigned_to_id.nil? && team_id.nil?

    team_ids = team_id ? TeamMember.where(team_id: team_id).pluck(:user_id) : []
    admin_ids = task.account.account_users.administrator.pluck(:user_id)
    visible_ids = [task.created_by_id, assigned_to_id, *team_ids, *admin_ids]
    users.select { |user| visible_ids.include?(user.id) }
  end
end
