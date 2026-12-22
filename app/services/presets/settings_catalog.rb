class Presets::SettingsCatalog
  AREAS = %w[attributes macros canned_responses labels].freeze
  GROUPS = %w[store appointments food services].freeze
  LABELS = {
    'store' => %w[order_followup return_review],
    'appointments' => %w[appointment_prep reschedule_request],
    'food' => %w[kitchen_check delivery_issue],
    'services' => %w[quote_followup service_review]
  }.freeze
  ATTRIBUTES = {
    'store' => { 'order_number' => 'text', 'delivery_date' => 'date' },
    'appointments' => { 'appointment_type' => 'list', 'appointment_reference' => 'text' },
    'food' => { 'food_order_number' => 'text', 'dietary_notes' => 'text' },
    'services' => { 'service_requested' => 'text', 'quote_budget' => 'number' }
  }.freeze
  REPLIES = {
    'store' => %w[order_status return_request],
    'appointments' => %w[appointment_request appointment_change],
    'food' => %w[menu_request delivery_details],
    'services' => %w[service_request quote_details]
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

    attributes = { attribute_key: id, attribute_model: id == 'dietary_notes' ? 'contact_attribute' : 'conversation_attribute',
                   attribute_display_type: ATTRIBUTES.fetch(group).fetch(id), attribute_display_name: text(area, id, 'title'),
                   attribute_description: text(area, id, 'description') }
    attributes[:attribute_values] = text(area, id, 'values') if id == 'appointment_type'
    [{ kind: area, key: id, attributes: attributes }]
  end

  def self.label(id)
    { kind: 'labels', key: id, attributes: { title: id.tr('_', '-'), description: text('labels', id, 'description'),
                                             color: '#1f93ff', show_on_sidebar: false } }
  end

  def self.macro(group, id)
    { kind: 'macros', key: id, attributes: { name: text('macros', id, 'title'), visibility: 'global', folder: group_name(group),
                                             actions: [{ action_name: 'add_private_note', action_params: [text('macros', id, 'note')] }] },
      label_key: id }
  end

  def self.reply(group, id)
    { kind: 'canned_responses', key: id, attributes: { short_code: id, content: text('canned_responses', id, 'content'),
                                                       category: group_name(group), visibility: 'global' } }
  end

  def self.group_name(group)
    I18n.t("settings_presets.groups.#{group}", raise: true)
  end

  def self.text(area, id, field)
    I18n.t("settings_presets.items.#{area}.#{id}.#{field}", raise: true)
  end
end
