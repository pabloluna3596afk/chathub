class DataExports::Contacts::Rows
  LABELS_COLUMN = 'labels'.freeze
  ASSIGNED_AGENT_COLUMN = 'assigned_agent'.freeze
  VIRTUAL_COLUMNS = %w[assigned_agent company_name city country].freeze
  # Force spreadsheet apps to treat these as text (avoid scientific notation).
  TEXT_FORCE_HEADERS = %w[phone_number document_number identifier contact_phone contact_document_number].freeze
  LABELS_DELIMITER = ','.freeze

  attr_reader :headers

  def initialize(account:, columns:)
    @account = account
    @headers = valid_headers(columns)
  end

  def available_columns
    Contact.column_names + VIRTUAL_COLUMNS + [LABELS_COLUMN] + contact_custom_attribute_keys
  end

  def for_batch(contacts)
    @contact_labels_by_id = nil
    preload_contact_labels(contacts) if headers.include?(LABELS_COLUMN)
    ActiveRecord::Associations::Preloader.new(records: contacts, associations: :assigned_agent).call if headers.include?(ASSIGNED_AGENT_COLUMN)
    contacts.map { |contact| headers.map { |header| value_for_header(contact, header) } }
  end

  private

  def value_for_header(contact, header)
    return contact_labels_by_id.fetch(contact.id, []).join(LABELS_DELIMITER) if header == LABELS_COLUMN
    return assigned_agent_name(contact) if header == ASSIGNED_AGENT_COLUMN
    return additional_attribute(contact, 'company_name') if header == 'company_name'
    return additional_attribute(contact, 'city') if header == 'city'
    return country_value(contact) if header == 'country'
    return custom_attribute_value(contact, header) if contact_custom_attribute_keys.include?(header)

    contact.send(header)
  end

  def custom_attribute_value(contact, header)
    value = contact.custom_attributes.to_h[header]
    value.is_a?(Array) ? value.to_json : value
  end

  def assigned_agent_name(contact)
    agent = contact.assigned_agent
    return '' unless agent

    agent.try(:available_name).presence || agent.name
  end

  def additional_attribute(contact, key)
    contact.additional_attributes.to_h[key].to_s
  end

  def country_value(contact)
    attrs = contact.additional_attributes.to_h
    attrs['country'].presence || attrs['country_code'].presence || contact.country_code.to_s
  end

  def approved_labels
    @approved_labels ||= @account.labels.pluck(:title)
  end

  def preload_contact_labels(contacts_to_export)
    contact_ids = contacts_to_export.map(&:id)
    return if contact_ids.blank?

    ActsAsTaggableOn::Tagging
      .joins(:tag)
      .where(context: LABELS_COLUMN, taggable_type: 'Contact', taggable_id: contact_ids)
      .where(tags: { name: approved_labels })
      .pluck(:taggable_id, 'tags.name')
      .each { |contact_id, label| contact_labels_by_id[contact_id] << label }
  end

  def contact_labels_by_id
    @contact_labels_by_id ||= Hash.new { |hash, contact_id| hash[contact_id] = [] }
  end

  def valid_headers(column_names)
    requested_headers = column_names.presence || default_columns
    collisions = requested_headers & contact_custom_attribute_keys & (Contact.column_names + VIRTUAL_COLUMNS + [LABELS_COLUMN])
    raise ActionController::ParameterMissing, I18n.t('errors.custom_attribute_value.csv_collision', key: collisions.join(', ')) if collisions.any?

    # Keep requested header order while allowing labels, virtual columns, and contact custom attributes.
    requested_headers.select do |header|
      header == LABELS_COLUMN ||
        VIRTUAL_COLUMNS.include?(header) ||
        Contact.column_names.include?(header) ||
        contact_custom_attribute_keys.include?(header)
    end.uniq
  end

  def contact_custom_attribute_keys
    @contact_custom_attribute_keys ||= @account.custom_attribute_definitions
                                               .contact_attribute
                                               .order(featured: :desc, attribute_display_name: :asc)
                                               .pluck(:attribute_key)
  end

  def default_columns
    %w[id name email document_number phone_number labels] + contact_custom_attribute_keys
  end
end
