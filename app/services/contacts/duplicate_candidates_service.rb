class Contacts::DuplicateCandidatesService
  IDENTITY_FIELDS = %w[phone_number email document_number name].freeze

  pattr_initialize [:account!, :user!, :contact!]

  def perform
    matches = IDENTITY_FIELDS.filter_map do |field|
      value = contact.public_send(field).to_s.strip
      next if value.blank? || (field == 'name' && value.split.size < 2)

      account.contacts.where("LOWER(BTRIM(contacts.#{field})) = ?", value.downcase)
    end
    return account.contacts.none if matches.empty?

    visible_contacts.where.not(id: contact.id).merge(matches.reduce(&:or)).order(:id)
  end

  def visible_contacts
    conversations = account.conversations
    contacts = account.contacts.where(id: accessible_conversations.select(:contact_id))
    return contacts unless include_unlinked_contacts?

    contacts.or(account.contacts.where.not(id: conversations.select(:contact_id)))
  end

  def mergeable?(candidate)
    mergeable_contacts.exists?(id: candidate.id)
  end

  def mergeable_contacts
    hidden = account.conversations.where.not(id: accessible_conversations.select(:id))
    visible_contacts.where.not(id: hidden.select(:contact_id))
  end

  private

  def accessible_conversations
    @accessible_conversations ||= ConversationPolicy::Scope.new(user_context, account.conversations).resolve
  end

  def user_context
    @user_context ||= { account: account, user: user, account_user: account.account_users.find_by!(user_id: user.id) }
  end

  def include_unlinked_contacts?
    true
  end
end

Contacts::DuplicateCandidatesService.prepend_mod_with('Contacts::DuplicateCandidatesService')
