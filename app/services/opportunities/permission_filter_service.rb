# A sale is another view of its conversation: whoever cannot see the conversation cannot see the sale.
# A sale without conversation or inbox stays open to everyone who uses Sales, like contacts.
class Opportunities::PermissionFilterService
  # The permissions that open every conversation of the member's inboxes.
  WHOLE_INBOX_PERMISSIONS = %w[agent conversation_manage].freeze

  pattr_initialize :opportunities, :user, :account

  def perform
    return opportunities.none unless account_user
    return opportunities if account_user.administrator?

    opportunities.where(visible_conversation.or(without_origin).or(whole_inbox))
                 .where(table[:conversation_id].not_eq(nil).or(table[:contact_id].in(visible_contacts.select(:id).arel)))
  end

  private

  def visible_contacts
    Contacts::PermissionFilterService.new(account.contacts, user, account).perform
  end

  def table
    Opportunity.arel_table
  end

  def account_user
    @account_user ||= AccountUser.find_by(account_id: account.id, user_id: user.id)
  end

  # Correlated by primary key, so the cost follows the sales listed and not the conversations of the account.
  # ConversationPolicy::Scope is the rule of the conversation detail: inbox, team and custom roles.
  def visible_conversation
    origin = account.conversations.where('conversations.id = opportunities.conversation_id')
    context = { user: user, account: account, account_user: account_user }
    ConversationPolicy::Scope.new(context, origin).resolve.select('1').arel.exists
  end

  def without_origin
    table[:conversation_id].eq(nil).and(table[:inbox_id].eq(nil))
  end

  # The conversation was deleted and only the inbox remains to decide.
  def whole_inbox
    inboxes = user.inboxes.where(account_id: account.id)
    inboxes = inboxes.none unless WHOLE_INBOX_PERMISSIONS.intersect?(account_user.permissions)
    table[:conversation_id].eq(nil).and(table[:inbox_id].in(inboxes.select(:id).arel))
  end
end
