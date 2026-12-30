class Whatsapp::CampaignDestination
  pattr_initialize [:inbox!]

  def call(contact)
    return [contact.phone_number, nil] if contact.phone_number.present?

    links = contact.contact_inboxes
    links = links.where(inbox_id: inbox.id) unless links.loaded?
    identities = links.select do |link|
      link.inbox_id == inbox.id && link.source_id.to_s.delete_prefix('whatsapp:').match?(RegexHelper::WHATSAPP_BSUID_REGEX)
    end
    return [nil, 'no phone number'] if identities.empty?
    return [identities.first.source_id, nil] if identities.one?

    [nil, 'multiple WhatsApp identities found']
  end
end
