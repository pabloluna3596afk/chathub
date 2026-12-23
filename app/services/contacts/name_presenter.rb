class Contacts::NamePresenter
  def self.usable?(name)
    name.to_s.gsub(/\p{Default_Ignorable_Code_Point}/u, '').match?(/[\p{L}\p{N}]/u)
  end

  def self.display(contact, fallback_label:, phone_visible: true, email_visible: true)
    return contact.name if visible_name?(contact, phone_visible: phone_visible, email_visible: email_visible)
    return formatted_phone(contact.phone_number) if phone_visible && contact.phone_number.present?
    return contact.email if email_visible && contact.email.present?

    social_name(contact, phone_visible: phone_visible, email_visible: email_visible) || fallback_label
  end

  def self.customer_name(name)
    usable?(name) ? name : ''
  end

  def self.social_name(contact, phone_visible:, email_visible:)
    attributes = contact.additional_attributes || {}
    social_names = [
      ['telegram', attributes['social_telegram_user_name']],
      ['whatsapp', attributes['social_whatsapp_user_name']],
      *attributes.fetch('social_profiles', {}).to_a
    ]
    social_name = social_names.find do |network, value|
      visible_social_name?(network, value, phone_visible: phone_visible, email_visible: email_visible)
    end
    social_name&.last
  end

  def self.visible_social_name?(network, value, phone_visible:, email_visible:)
    return false if value.blank?
    return false if !phone_visible && (network == 'whatsapp' || value.match?(/\A[+\d\s().-]+\z/u))
    return false if !email_visible && value.match?(/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/u)

    true
  end

  def self.visible_name?(contact, phone_visible:, email_visible:)
    return false unless usable?(contact.name)

    name = contact.name.strip
    return false if !phone_visible && private_phone_name?(name, contact.phone_number)
    return false if !email_visible && contact.email.present? && name.casecmp?(contact.email)

    true
  end

  def self.private_phone_name?(name, phone)
    phone.present? && name.match?(/\A[+\d\s().-]+\z/u) && name.gsub(/\D/u, '') == phone.gsub(/\D/u, '')
  end

  def self.formatted_phone(phone)
    parsed = TelephoneNumber.parse(phone)
    parsed.valid? ? parsed.international_number : phone
  end

  private_class_method :social_name, :visible_social_name?, :visible_name?, :private_phone_name?, :formatted_phone
end
