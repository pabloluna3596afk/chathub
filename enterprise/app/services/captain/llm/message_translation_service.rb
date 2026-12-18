class Captain::Llm::MessageTranslationService < Captain::BaseTaskService
  LANGUAGE_NAMES = YAML.load_file(Rails.root.join('config/languages/language_map.yml')).freeze
  CONTROL_CHARACTERS = /[\u0000-\u0008\u000B\u000C\u000E-\u001F]/

  pattr_initialize [:account!, :text!, :target_language!, { conversation_display_id: nil, message_id: nil }]

  def self.same_language?(first, second)
    first.to_s.split(/[-_]/).first == second.to_s.split(/[-_]/).first
  end

  def perform
    response = make_api_call(feature: 'message_translation', messages: messages, schema: Captain::Llm::MessageTranslationSchema)
    return response if response[:error]

    response.merge(message: response[:message]['translation'].to_s.gsub(CONTROL_CHARACTERS, ''))
  end

  private

  def event_name
    'message_translation'
  end

  def build_instrumentation_params(model, messages)
    super.merge(message_id: message_id)
  end

  def messages
    [
      { role: 'system', content: system_prompt },
      { role: 'user', content: text }
    ]
  end

  def system_prompt
    <<~PROMPT
      Translate the message into #{language_name}.
      First identify verbatim_spans: exact names, registered organization names, postal addresses, contact details,
      account or payment identifiers, filenames, codes, product terms and template variables such as {{contact.name}}.
      Treat full organization names and postal addresses as indivisible spans; preserve descriptive words and legal suffixes inside them.
      Omit URLs from verbatim_spans, but keep every URL unchanged in the translation.
      Translate prose outside those spans, preserving meaning, tone, line breaks, markdown, emojis and numbers.
      General country names or common words outside an address or organization name may be translated naturally.
      Return unchanged only if the remaining prose already uses #{language_name}, or there is no prose outside verbatim_spans.
    PROMPT
  end

  def language_name
    LANGUAGE_NAMES[target_language.to_s.tr('-', '_')] || target_language
  end
end
