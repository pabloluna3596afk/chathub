class Contacts::DuplicateCandidatesService
  IDENTITY_FIELDS = %w[phone_number email document_number name].freeze
  CANDIDATE_LIMIT = 20

  pattr_initialize [:account!, :user!, :contact!]

  def perform
    matches = IDENTITY_FIELDS.filter_map do |field|
      value = contact.public_send(field).to_s.strip
      next if value.blank? || (field == 'name' && value.split.size < 2)

      matching_contacts(field, value)
    end
    return account.contacts.none if matches.empty?

    visible_contacts.where.not(id: contact.id).merge(matches.reduce(&:or)).order(:id).limit(CANDIDATE_LIMIT)
  end

  def visible_contacts
    conversations = account.conversations
    contacts = account.contacts.where(id: accessible_conversations.select(:contact_id))
    return contacts unless include_unlinked_contacts?

    unlinked = conversations.where('conversations.contact_id = contacts.id').arel.exists.not
    contacts.or(account.contacts.where(unlinked))
  end

  def mergeable?(candidate)
    mergeable_contacts.exists?(id: candidate.id)
  end

  def mergeable_contacts
    hidden = account.conversations.where.not(id: accessible_conversations.select(:id))
    visible_contacts.where(hidden.where('conversations.contact_id = contacts.id').arel.exists.not)
  end

  private

  def matching_contacts(field, value)
    case field
    when 'phone_number'
      account.contacts.where(phone_number: value)
    when 'email'
      account.contacts.where('LOWER(contacts.email) = ?', value.downcase)
    else
      account.contacts.where("contacts.#{field} ILIKE ?", "%#{Contact.sanitize_sql_like(value)}%")
             .where("LOWER(BTRIM(contacts.#{field})) = ?", value.downcase)
    end
  end

  def accessible_conversations
    @accessible_conversations ||= ConversationPolicy::Scope.new(user_context, account.conversations).resolve
  end

  def user_context
    @user_context ||= {
      account: account,
      user: user,
      account_user: user.is_a?(AgentBot) ? nil : account.account_users.find_by!(user_id: user.id)
    }
  end

  def include_unlinked_contacts?
    true
  end
end

Contacts::DuplicateCandidatesService.prepend_mod_with('Contacts::DuplicateCandidatesService')
