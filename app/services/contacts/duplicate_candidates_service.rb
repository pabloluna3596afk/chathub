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
    visible = Conversations::PermissionFilterService.new(conversations, user, account).perform
    contacts = account.contacts.where(id: visible.select(:contact_id))
    return contacts unless include_unlinked_contacts?

    contacts.or(account.contacts.where.not(id: conversations.select(:contact_id)))
  end

  def mergeable?(candidate)
    conversations = account.conversations.where(contact_id: candidate.id)
    visible = Conversations::PermissionFilterService.new(conversations, user, account).perform
    !conversations.where.not(id: visible.select(:id)).exists?
  end

  private

  def include_unlinked_contacts?
    true
  end
end

Contacts::DuplicateCandidatesService.prepend_mod_with('Contacts::DuplicateCandidatesService')
