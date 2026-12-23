class Presets::SettingsCatalog
  AREAS = %w[attributes macros canned_responses labels].freeze
  GROUPS = %w[store appointments food services].freeze
  LABELS = {
    'store' => %w[order_followup return_review payment_pending size_exchange stock_check],
    'appointments' => %w[appointment_prep reschedule_request appointment_confirmation waiting_list appointment_no_show],
    'food' => %w[kitchen_check delivery_issue new_food_order table_reservation food_payment_pending],
    'services' => %w[quote_followup service_review technical_visit warranty_review work_completed]
  }.freeze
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

  def self.items(area)
    GROUPS.flat_map do |group|
      ids = case area
            when 'attributes' then ATTRIBUTES.fetch(group).keys
            when 'canned_responses' then REPLIES.fetch(group)
            else LABELS.fetch(group)
            end
      ids.map do |id|
        { id: id, group: group, title: text(area, id, 'title'), description: text(area, id, 'description'),
          resources: resources(area, group, id) }
      end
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
    { kind: 'labels', key: id, attributes: { title: id.tr('_', '-'), description: text('labels', id, 'description'),
                                             color: '#1f93ff', show_on_sidebar: false } }
  end

  def self.macro(group, id)
    { kind: 'macros', key: id, attributes: { name: text('macros', id, 'title'), visibility: 'global', folder: group_name(group),
                                             actions: [{ action_name: 'add_private_note', action_params: [text('macros', id, 'note')] }] },
      label_key: id == 'food_payment_pending' ? 'payment_pending' : id }
  end

  def self.reply(group, id)
    { kind: 'canned_responses', key: id, attributes: { short_code: id, content: text('canned_responses', id, 'content'),
                                                       category: group_name(group), visibility: 'global' } }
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
