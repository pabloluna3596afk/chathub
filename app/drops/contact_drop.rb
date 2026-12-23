class ContactDrop < BaseDrop
  def initialize(contact, template: false)
    super(contact)
    @template = template
  end

  def with_template_name_fallback
    self.class.new(@obj, template: true)
  end

  def name_unavailable?
    !Contacts::NamePresenter.usable?(@obj.try(:name))
  end

  # Without any stored name the data is missing, and automatic sends must still be omitted.
  def name_missing?
    @obj.try(:name).blank?
  end

  def name_fallback
    I18n.t('contacts.template_name', locale: @obj.account.locale.presence || I18n.default_locale) if @template
  end

  def name
    return '' unless Contacts::NamePresenter.usable?(@obj.try(:name))

    @obj.try(:name).try(:split).try(:map, &:capitalize).try(:join, ' ')
  end

  def email
    @obj.try(:email)
  end

  def phone_number
    @obj.try(:phone_number)
  end

  def phone
    @obj.try(:phone_number)
  end

  def first_name
    # nil keeps Liquid conditions on a missing first or last name falsy.
    return unless Contacts::NamePresenter.usable?(@obj.try(:name))

    @obj.try(:name).try(:split).try(:first).try(:capitalize)
  end

  def last_name
    return unless Contacts::NamePresenter.usable?(@obj.try(:name))

    @obj.try(:name).try(:split).try(:last).try(:capitalize) if @obj.try(:name).try(:split).try(:size).to_i > 1
  end

  def document_number
    @obj.try(:document_number)
  end

  def identifier
    @obj.try(:identifier)
  end

  def country_code
    @obj.try(:country_code)
  end

  def city
    @obj.try(:additional_attributes).try(:[], 'city')
  end

  def company_name
    @obj.try(:additional_attributes).try(:[], 'company_name')
  end

  def assigned_agent
    agent = @obj.try(:assigned_agent)
    agent.present? ? UserDrop.new(agent) : nil
  end

  def custom_attribute
    custom_attributes = @obj.try(:custom_attributes) || {}
    custom_attributes.transform_keys(&:to_s)
  end
end
