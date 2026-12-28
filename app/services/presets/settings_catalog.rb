class Presets::SettingsCatalog
  AREAS = %w[attributes macros canned_responses labels].freeze
  GROUPS = %w[store appointments food services].freeze
  LABELS = {
    'store' => %w[order_followup return_review payment_pending size_exchange stock_check],
    'appointments' => %w[appointment_prep reschedule_request appointment_confirmation waiting_list appointment_no_show],
    'food' => %w[kitchen_check delivery_issue new_food_order table_reservation food_payment_pending],
    'services' => %w[quote_followup service_review technical_visit warranty_review work_completed]
  }.freeze
  CONTACT_LABELS = {
    'general' => %w[vip_customer frequent_customer prospect inactive_customer supplier referred_customer],
    'store' => %w[wholesaler], 'appointments' => %w[ongoing_treatment],
    'food' => %w[business_customer], 'services' => %w[active_contract]
  }.freeze
  GENERAL_CONVERSATION_LABELS = %w[price_inquiry complaint invoice_pending payment_proof_received].freeze
  ATTRIBUTES = {
    'store' => { 'order_number' => 'text', 'delivery_date' => 'date', 'clothing_size' => 'text', 'product_color' => 'text',
                 'tracking_number' => 'text', 'payment_method' => 'list', 'return_reason' => 'list', 'delivery_address' => 'text' },
    'appointments' => { 'appointment_type' => 'list', 'appointment_reference' => 'text', 'preferred_professional' => 'text',
                        'preferred_time' => 'list', 'first_visit' => 'checkbox', 'appointment_reason' => 'text', 'appointment_location' => 'text' },
    'food' => { 'food_order_number' => 'text', 'table_number' => 'text', 'order_type' => 'list', 'party_size' => 'number',
                'requested_time' => 'text', 'food_delivery_address' => 'text', 'food_payment_method' => 'list', 'dietary_notes' => 'text' },
    'services' => { 'service_requested' => 'text', 'quote_budget' => 'number', 'work_address' => 'text', 'preferred_date' => 'date',
                    'service_urgency' => 'list', 'quote_number' => 'text', 'equipment_model' => 'text' }
  }.freeze
  SHARED_ATTRIBUTE_KEYS = { 'food_order_number' => 'order_number', 'food_delivery_address' => 'delivery_address',
                            'food_payment_method' => 'payment_method' }.freeze
  LEGACY_ATTRIBUTE_KEYS = { 'order_number' => 'food_order_number' }.freeze
  CONTACT_ATTRIBUTES = %w[dietary_notes preferred_professional].freeze
  LIST_ATTRIBUTES = %w[appointment_type order_type payment_method return_reason preferred_time service_urgency].freeze
  REPLIES = {
    'store' => %w[order_status return_request payment_reminder size_exchange_request stock_request],
    'appointments' => %w[appointment_request appointment_change appointment_confirmation_request waiting_list_request missed_appointment],
    'food' => %w[menu_request delivery_details new_food_order_request table_reservation_request food_payment_reminder],
    'services' => %w[service_request quote_details technical_visit_request warranty_request work_completion]
  }.freeze

  LABEL_COLORS = %w[#1f93ff #30a46c #e5870b #e5484d #8e4ec6 #12a594 #d6409f #3e63dd #f76b15 #00a2c7 #6a9a23 #ab4aba].freeze
  LANGUAGES = %w[en es].freeze

  # `locale` is the language of the account: it decides the names of what gets created.
  # Titles and descriptions shown in the library keep following the viewer's language.
  def self.items(area, locale: nil)
    return label_items(locale) if area == 'labels'

    GROUPS.flat_map do |group|
      ids = case area
            when 'attributes' then ATTRIBUTES.fetch(group).keys
            when 'canned_responses' then REPLIES.fetch(group)
            else LABELS.fetch(group)
            end
      ids.map { |id| item(area, group, id, locale) }
    end
  end

  def self.label_items(locale)
    contacts = CONTACT_LABELS.flat_map do |group, ids|
      ids.map { |id| item('labels', group, id, locale).merge(target: 'contact') }
    end
    conversations = { 'general' => GENERAL_CONVERSATION_LABELS }.merge(LABELS).flat_map do |group, ids|
      ids.map { |id| item('labels', group, id, locale).merge(target: 'conversation') }
    end
    contacts + conversations
  end

  def self.item(area, group, id, locale)
    resources = I18n.with_locale(locale || I18n.locale) { resources(area, group, id) }
    primary = resources.last
    { id: id, group: group, title: text(area, id, 'title'), description: description(area, id, primary),
      display_name: display_name(area, primary), resources: resources }
  end

  # Rows must differ from each other: replies show their message and macros their private note.
  def self.description(area, id, primary)
    attributes = primary[:attributes]
    case area
    when 'canned_responses' then attributes[:content]
    when 'macros' then attributes[:actions].find { |action| action[:action_name] == 'add_private_note' }[:action_params].first
    else text(area, id, 'description')
    end
  end

  def self.display_name(area, primary)
    case area
    when 'labels' then primary[:attributes][:title]
    when 'canned_responses' then "/#{primary[:attributes][:short_code]}"
    end
  end

  def self.resources(area, group, id)
    return [label(id)] if area == 'labels'
    return [label(id), macro(group, id)] if area == 'macros'
    return [reply(group, id)] if area == 'canned_responses'

    key = SHARED_ATTRIBUTE_KEYS.fetch(id, id)
    attributes = { attribute_key: key, attribute_model: CONTACT_ATTRIBUTES.include?(key) ? 'contact_attribute' : 'conversation_attribute',
                   attribute_display_type: ATTRIBUTES.fetch(group).fetch(id), attribute_display_name: text(area, id, 'title'),
                   attribute_description: text(area, id, 'description') }
    attributes[:attribute_values] = text(area, id, 'values') if LIST_ATTRIBUTES.include?(key)
    [{ kind: area, key: key, attributes: attributes }]
  end

  def self.label(id)
    id = 'payment_pending' if id == 'food_payment_pending'
    { kind: 'labels', key: id, aliases: aliases('labels', id, 'name', id.tr('_', '-')),
      attributes: { title: text('labels', id, 'name'), description: text('labels', id, 'description'),
                    color: LABEL_COLORS[label_keys.index(id) % LABEL_COLORS.size], show_on_sidebar: false } }
  end

  def self.macro(group, id)
    { kind: 'macros', key: id, attributes: { name: text('macros', id, 'title'), visibility: 'global', folder: group_name(group),
                                             actions: [{ action_name: 'add_private_note', action_params: [text('macros', id, 'note')] }] },
      label_key: id == 'food_payment_pending' ? 'payment_pending' : id }
  end

  def self.reply(group, id)
    { kind: 'canned_responses', key: id, aliases: aliases('canned_responses', id, 'code', id),
      attributes: { short_code: text('canned_responses', id, 'code'), content: text('canned_responses', id, 'content'),
                    category: group_name(group), visibility: 'global' } }
  end

  def self.label_keys
    @label_keys ||= begin
      historical = LABELS.values.flatten.map { |id| id == 'food_payment_pending' ? 'payment_pending' : id }.uniq
      historical + CONTACT_LABELS.values.flatten + GENERAL_CONVERSATION_LABELS
    end
  end

  # Names this resource may already have in an account: every language we ship plus the old English key.
  def self.aliases(area, id, field, legacy)
    names = LANGUAGES.map { |language| I18n.t("settings_presets.items.#{area}.#{id}.#{field}", locale: language, default: nil) }
    (names << legacy).compact.uniq
  end

  def self.group_name(group)
    I18n.t("settings_presets.groups.#{group}", raise: true)
  end

  def self.text(area, id, field)
    id = SHARED_ATTRIBUTE_KEYS.fetch(id, id) if area == 'attributes'
    id = 'payment_pending' if area == 'labels' && id == 'food_payment_pending'
    I18n.t("settings_presets.items.#{area}.#{id}.#{field}", raise: true)
  end
end
