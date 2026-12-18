class Captain::Llm::LanguageDetectionService < Captain::BaseTaskService
  MAX_TEXT_LENGTH = 1500

  pattr_initialize [:account!, :text!, { conversation_display_id: nil, message_id: nil, context: nil }]

  def perform
    make_api_call(feature: 'language_detection', messages: messages, schema: Captain::Llm::LanguageDetectionSchema)
  end

  def detect
    response = perform
    @failed = response[:error].present?
    Rails.logger.warn("[AutoTranslate] language detection failed: #{response[:error]}") if response[:error]
    build_detection(response[:message])
  end

  def language
    detect[:language]
  end

  def failed?
    @failed == true
  end

  private

  def build_detection(payload)
    return { language: nil, translatable: true } unless payload.is_a?(Hash)

    prose = payload['translatable_text']
    has_prose = prose.nil? || prose.to_s.match?(/\p{L}/)
    code = payload['language']
    language = code unless !has_prose || code.blank? || code == 'und'
    { language: language, translatable: has_prose || text.to_s.length > MAX_TEXT_LENGTH }
  end

  def event_name
    'language_detection'
  end

  def build_instrumentation_params(model, messages)
    super.merge(message_id: message_id)
  end

  def counts_toward_usage?
    true
  end

  def messages
    [
      { role: 'system', content: system_prompt },
      { role: 'user', content: user_content }
    ]
  end

  def user_content
    sample = text.to_s[0...MAX_TEXT_LENGTH]
    return sample if context.blank?

    "Recent conversation context (for disambiguation only; do not detect language from this):\n#{context}\n\nMessage to analyze:\n#{sample}"
  end

  def system_prompt
    <<~PROMPT
      Identify the language of this customer support message.
      First identify non-prose verbatim_entities: proper names, registered organization names, postal addresses,
      contact details, account or payment identifiers, filenames, codes and bare field labels introducing them.
      Treat a full address or organization name as one indivisible entity, including street designations and legal suffixes.
      Leave verbatim_entities empty when clear conversational prose dominates; omit long URLs.
      In translatable_text, copy up to the first 10 words of prose after removing entities and URLs, or an empty string if none remains.
      Return the BCP 47 language tag of that prose, including a region or script only when clear (pt-BR, zh-TW, zh-CN).
      Romanized prose counts as its language. For mixed language prose use the language of its grammar, not borrowed nouns or terms.
      Return und when prose is empty or ambiguous (OK, No, numbers, emoji). A distinctive word such as Thanks, Merci or Gracias has a language.
      Typos and slang can resemble other languages; return und unless the words clearly belong to one language.
      Use recent context only to disambiguate entities or ambiguous words. Never detect the language of the context itself.
    PROMPT
  end
end
