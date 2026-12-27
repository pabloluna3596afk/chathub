class DataImport::ContactManager
  def initialize(account)
    @account = account
  end

  def build_contact(params)
    contact = find_or_initialize_contact(params)
    update_contact_attributes(params, contact)
    assign_company(params, contact)
    contact
  end

  def update_company_statistics(contact_ids)
    return unless companies_enabled?

    @account.contacts.where(id: contact_ids).where.not(company_id: nil).group(:company_id)
            .pluck(:company_id, Arel.sql('COUNT(*)'), Arel.sql('MAX(last_activity_at)')).each do |company_id, count, last_activity_at|
      Company.update_counters(company_id, contacts_count: count) # rubocop:disable Rails/SkipsModelValidations
      @account.companies.find(company_id).record_activity_at!(last_activity_at) if last_activity_at
    end
  end

  def find_or_initialize_contact(params)
    contact = find_existing_contact(params)
    document_number = normalized_document_number(params[:document_number])
    contact_params = params.slice(:email, :identifier, :phone_number)
    contact_params[:document_number] = document_number if document_number.present?
    contact_params[:phone_number] = format_phone_number(contact_params[:phone_number]) if contact_params[:phone_number].present?
    contact ||= @account.contacts.new(contact_params)
    contact
  end

  def find_existing_contact(params)
    contact = find_contact_by_identifier(params)
    contact ||= find_contact_by_document_number(params)
    contact ||= find_contact_by_email(params)
    contact ||= find_contact_by_phone_number(params)

    update_contact_with_merged_attributes(params, contact) if contact.present? && contact.valid?
    contact
  end

  def find_contact_by_identifier(params)
    return unless params[:identifier]

    @account.contacts.find_by(identifier: params[:identifier])
  end

  def find_contact_by_document_number(params)
    document_number = normalized_document_number(params[:document_number])
    return unless document_number

    @account.contacts.find_by(document_number: document_number)
  end

  def find_contact_by_email(params)
    return unless params[:email]

    @account.contacts.from_email(params[:email])
  end

  def find_contact_by_phone_number(params)
    return unless params[:phone_number]

    @account.contacts.find_by(phone_number: format_phone_number(params[:phone_number]))
  end

  def format_phone_number(phone_number)
    phone_number = phone_number.delete_prefix("'") if phone_number.match?(/\A'\+[1-9]\d{1,14}\z/)
    phone_number.start_with?('+') ? phone_number : "+#{phone_number}"
  end

  def update_contact_with_merged_attributes(params, contact)
    document_number = normalized_document_number(params[:document_number])
    contact.identifier = params[:identifier] if params[:identifier].present?
    contact.document_number = document_number if document_number.present?
    contact.email = params[:email] if params[:email].present?
    contact.phone_number = format_phone_number(params[:phone_number]) if params[:phone_number].present?
    update_contact_attributes(params, contact)
    assign_company(params, contact)
    contact.save
  end

  private

  def normalized_document_number(value)
    value.to_s.strip.presence
  end

  def update_contact_attributes(params, contact)
    contact.name = params[:name] if params[:name].present?
    document_number = normalized_document_number(params[:document_number])
    contact.document_number = document_number if document_number.present?
    update_company_attributes(params, contact)
    contact.additional_attributes[:city] = params[:city] if params[:city].present?
    contact.assign_attributes(
      custom_attributes: Variables::Writer.new(account: @account).patch(
        scope: 'contact', current: contact.custom_attributes,
        values: custom_fields(params)
      )
    )
  end

  def update_company_attributes(params, contact)
    contact.additional_attributes ||= {}
    contact.additional_attributes[:company_name] = params[:company_name] if params[:company_name].present?
    contact.additional_attributes[:company_domain] = params[:company_domain] if params[:company_domain].present? && !companies_enabled?
  end

  def companies_enabled?
    @account.feature_enabled?('companies')
  end

  def custom_fields(params)
    fields = params.except(:identifier, :document_number, :email, :name, :phone_number, :company_name, :company_domain, :city, :labels, :id)
    if params[:company_domain].present? && !companies_enabled? &&
       @account.custom_attribute_definitions.contact_attribute.exists?(attribute_key: 'company_domain')
      fields[:company_domain] = params[:company_domain]
    end
    fields
  end

  def assign_company(params, contact)
    return unless companies_enabled? && params.slice(:company_name, :company_domain).compact_blank.present?
    return unless contact.valid?

    company = Contacts::CompanyAssociationService.new.find_or_create_by_name_or_domain(
      @account, name: params[:company_name], domain: company_domain(params[:company_domain])
    )
    contact.company = company
    contact.additional_attributes['company_name'] = company.name
  end

  def company_domain(value)
    domain = value&.strip
    return domain unless domain&.match?(%r{\Ahttps?://}i)

    URI.parse(domain).host.presence || domain
  rescue URI::InvalidURIError
    domain
  end
end
