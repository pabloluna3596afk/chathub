class Contacts::NamePresenter
  def self.usable?(name)
    name.to_s.gsub(/\p{Default_Ignorable_Code_Point}/u, '').match?(/[\p{L}\p{N}]/u)
  end

  # Phone and email share record visibility; there is no field-level permission.
  def self.display(contact, fallback_label:)
    return contact.name if usable?(contact.name)
    return formatted_phone(contact.phone_number) if contact.phone_number.present?
    return contact.email if contact.email.present?

    social_name(contact) || fallback_label
  end

  def self.customer_name(name)
    usable?(name) ? name : ''
  end

  def self.social_name(contact)
    attributes = contact.additional_attributes || {}
    profiles = attributes['social_profiles']
    [attributes['social_telegram_user_name'], attributes['social_whatsapp_user_name'],
     *(profiles.is_a?(Hash) ? profiles.values : [])].find(&:present?)
  end

  def self.formatted_phone(phone)
    parsed = TelephoneNumber.parse(phone)
    parsed.valid? ? parsed.international_number : phone
  end

  private_class_method :social_name, :formatted_phone
end
