class Reports::PanelAccess
  def initialize(account:, user:)
    @account = account
    @user = user
  end

  def administrator?
    membership&.administrator? || false
  end

  def readable?(panel)
    readable_panels([panel]).any?
  end

  # Membership and teams are read once per call, however many panels are listed.
  def readable_panels(panels)
    member = membership
    return [] unless member

    own = panels.select { |panel| panel.account_id == @account.id }
    return own if member.administrator?

    teams = nil
    own.select { |panel| shared_with_user?(panel.sharing) { teams ||= team_ids } }
  end

  def authorize!(panel)
    raise Pundit::NotAuthorizedError unless readable?(panel)
  end

  private

  def shared_with_user?(sharing)
    case sharing['mode']
    when 'account' then true
    when 'agents' then sharing.fetch('agent_ids', []).include?(@user.id)
    when 'teams' then sharing.fetch('team_ids', []).intersect?(yield)
    else false
    end
  end

  def team_ids
    TeamMember.uncached do
      TeamMember.joins(:team).where(user_id: @user.id, teams: { account_id: @account.id }).pluck(:team_id)
    end
  end

  def membership
    AccountUser.uncached { @account.account_users.find_by(user_id: @user.id) }
  end
end
