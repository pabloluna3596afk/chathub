class Contacts::PermissionFilterService
  attr_reader :contacts, :user, :account, :membership

  def initialize(contacts, user, account, membership: nil)
    @contacts = contacts.where(account_id: account.id)
    @user = user
    @account = account
    @membership = membership || (account.account_users.find_by(user_id: user.id) if user.is_a?(User))
  end

  def perform
    return contacts if visibility == 'all'
    return contacts.none unless visibility == 'inbox'

    accessible_contacts
  end

  def visibility
    return 'all' unless user.is_a?(User)
    return 'none' unless membership
    return 'all' if membership.administrator?

    account.settings.fetch('agent_contact_visibility', 'all')
  end

  def readable?
    visibility != 'none'
  end

  def export?
    return false unless membership
    return true if membership.administrator?

    readable? && account.settings.fetch('agent_contact_export', false)
  end

  private

  def accessible_contacts
    inboxes = user.inboxes.where(account_id: account.id).select(:id)
    channels = ContactInbox.where(inbox_id: inboxes).select(:contact_id)
    conversations = account.conversations.where(inbox_id: inboxes).select(:contact_id)
    contacts.where(id: channels).or(contacts.where(id: conversations)).or(contacts.where(assigned_agent_id: user.id))
  end
end

Contacts::PermissionFilterService.prepend_mod_with('Contacts::PermissionFilterService')
