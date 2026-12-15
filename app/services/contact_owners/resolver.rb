class ContactOwners::Resolver
  Decision = Struct.new(:kind, :owner, keyword_init: true)

  def initialize(conversation)
    @conversation = conversation
  end

  def perform
    return Decision.new(kind: :normal) unless @conversation.account.contact_owner_enabled?

    owner = eligible_owner
    return Decision.new(kind: :normal) unless owner
    return Decision.new(kind: :assign, owner: owner) if online?(owner) || policy == 'always'

    Decision.new(kind: policy == 'reserve' ? :reserve : :normal, owner: owner)
  end

  def eligible_owner
    id = @conversation.contact.assigned_agent_id
    owner = @conversation.account.users.find_by(id: id)
    return unless owner&.confirmed? && @conversation.inbox.members.exists?(id: owner.id)
    return if @conversation.team_id && !@conversation.team.members.exists?(id: owner.id)

    owner
  end

  def online?(owner)
    OnlineStatusTracker.get_available_users(@conversation.account_id)[owner.id.to_s] == 'online'
  end

  private

  def policy
    @conversation.account.settings.fetch('contact_owner_offline_policy', 'normal')
  end
end
