class Calendar::ExternalNotices::Templates
  NAMES = { 'booking' => 'cita_externo_nueva', 'change' => 'cita_externo_cambio', 'daily' => 'cita_externo_agenda' }.freeze

  def self.template_kind(kind)
    %w[reschedule cancellation].include?(kind) ? 'change' : kind
  end

  def self.variables(kind)
    return %w[name count date time] if kind == 'daily'

    %w[name appointment date time] + (kind == 'change' ? ['state'] : [])
  end

  def self.language(account)
    Calendar::TemplateDefinitions.language(account)
  end

  def self.text(key, account, **values)
    I18n.t("calendar_external.#{key}", locale: language(account), **values)
  end

  def self.actions(kind)
    return %w[accept decline] if %w[booking reschedule].include?(kind)
    return ['view'] if kind == 'daily'

    []
  end

  def self.definition(kind, account)
    kind = template_kind(kind)
    body = text(kind, account, **variables(kind).each_with_index.to_h { |key, index| [key.to_sym, "{{#{index + 1}}}"] })
    examples = ['Ana', kind == 'daily' ? '3' : 'Consulta', '28/12/2026', '10:00']
    examples << text('state_reschedule', account) if kind == 'change'
    components = [{ type: 'BODY', text: body, example: { body_text: [examples] } }]
    buttons = actions(kind).map { |action| { type: 'QUICK_REPLY', text: text(action, account) } }
    components << { type: 'BUTTONS', buttons: buttons } if buttons.any?
    { name: NAMES.fetch(kind), language: language(account), category: 'UTILITY', components: components }
  end

  def self.approved?(channel, kind)
    definition = definition(kind, channel.account).deep_stringify_keys
    Array(channel.message_templates).any? do |template|
      template.slice('name', 'language', 'category') == definition.slice('name', 'language', 'category') &&
        template['status'] == 'APPROVED' &&
        template.fetch('components', []).map { |part| part.except('example') } ==
          definition.fetch('components').map { |part| part.except('example') }
    end
  end

  def self.parameters(notice)
    values = notice.snapshot.fetch('values')
    kind = template_kind(notice.kind)
    body = { type: 'body', parameters: variables(kind).map { |key| { type: 'text', text: values.fetch(key).to_s.squish } } }
    buttons = actions(kind).each_with_index.map do |action, index|
      { type: 'button', sub_type: 'quick_reply', index: index.to_s,
        parameters: [{ type: 'payload', payload: "calendar-external:#{notice.reply_token}:#{action}" }] }
    end
    { name: NAMES.fetch(kind), lang_code: language(notice.calendar_resource.account), parameters: [body, *buttons] }
  end
end
