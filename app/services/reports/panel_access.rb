class Reports::PanelAccess
  def initialize(account:, user:)
    @account = account
    @user = user
  end

  def administrator?
    membership&.administrator? || false
  end

  def readable?(panel)
    return false unless panel.account_id == @account.id && membership
    return true if administrator?

    sharing = panel.sharing
    case sharing['mode']
    when 'account' then true
    when 'agents' then sharing.fetch('agent_ids', []).include?(@user.id)
    when 'teams'
      TeamMember.uncached do
        TeamMember.joins(:team).exists?(user_id: @user.id, teams: { account_id: @account.id }, team_id: sharing.fetch('team_ids', []))
      end
    else false
    end
  end

  def authorize!(panel)
    raise Pundit::NotAuthorizedError unless readable?(panel)
  end

  private

  def membership
    AccountUser.uncached { @account.account_users.find_by(user_id: @user.id) }
  end
end
